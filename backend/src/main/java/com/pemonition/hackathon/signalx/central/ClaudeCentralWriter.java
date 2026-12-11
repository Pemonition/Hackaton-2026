package com.pemonition.hackathon.signalx.central;

import com.anthropic.client.AnthropicClient;
import com.anthropic.models.messages.Message;
import com.anthropic.models.messages.MessageCreateParams;
import com.anthropic.models.messages.OutputConfig;
import com.anthropic.models.messages.TextBlock;
import com.pemonition.hackathon.signalx.central.CentralModel.Facts;
import com.pemonition.hackathon.signalx.central.CentralModel.Line;
import com.pemonition.hackathon.signalx.central.CentralModel.Persona;
import com.pemonition.hackathon.signalx.central.CentralModel.UpdateKind;
import com.pemonition.hackathon.signalx.central.CentralModel.Written;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.stream.Collectors;

/**
 * Claude writes the messages. A small model plays the customer; the support desk model answers using only the
 * facts block. Any failure, refusal or empty answer falls back to the fixed template, so the demo never breaks.
 */
public class ClaudeCentralWriter implements CentralWriter {
    private static final Logger log = LoggerFactory.getLogger(ClaudeCentralWriter.class);
    private static final DateTimeFormatter TIME = DateTimeFormatter.ofPattern("HH:mm").withZone(ZoneId.of("America/Sao_Paulo"));
    private static final int MAX_CHARS = 600;

    private static final String CUSTOMER_SYSTEM = """
            Você interpreta um cliente fictício de um provedor de internet por fibra óptica, numa simulação de \
            demonstração com dados sintéticos. Escreva UMA mensagem curta de WhatsApp (1 ou 2 frases, português \
            do Brasil, tom informal) como esse cliente escreveria para a central de atendimento.
            Use só o que o cliente percebe (está sem internet, está lenta, recebeu um SMS). O cliente não sabe a \
            causa técnica. Não invente nomes de empresas reais, endereços, telefones nem dados pessoais.
            Responda apenas com o texto da mensagem, sem aspas.""";

    private static final String CENTRAL_SYSTEM = """
            Você é a atendente virtual da central SignalX, um provedor de internet por fibra óptica (simulação com \
            dados sintéticos). Responda ao cliente no WhatsApp em português do Brasil: no máximo 3 frases, \
            cordial, clara e sem jargão técnico.
            Regras:
            - Use SOMENTE os fatos do bloco FATOS. Nunca invente causa, horário, previsão, protocolo ou compensação.
            - MASSIVE_INCIDENT: confirme que a falha na região já é conhecida, cite o código da ocorrência e a \
            previsão exatamente como está nos fatos, e diga que não precisa abrir chamado (o aviso de normalização \
            chega por SMS). Se o cliente já recebeu o SMS, reconheça isso.
            - ISOLATED_OUTAGE: diga que a rede da região está normal, peça para desligar o roteador da tomada por \
            30 segundos e ligar de novo, e ofereça abrir um chamado técnico se não voltar.
            - UNDER_ANALYSIS: diga que a queda é recente e que a rede da região está sendo analisada; prometa \
            retorno em alguns minutos, sem dar horário.
            - ONLINE: diga que a conexão aparece normal agora e sugira reiniciar o roteador se estiver lenta.
            Responda apenas com o texto da mensagem, sem aspas e sem assinatura.""";

    private static final String UPDATE_SYSTEM = """
            Você é a atendente virtual da central SignalX, um provedor de internet por fibra óptica (simulação com \
            dados sintéticos). A conversa com o cliente já está aberta no WhatsApp. Escreva UMA nova mensagem \
            proativa, em português do Brasil, no máximo 2 frases, cordial e sem jargão técnico, repassando ao \
            cliente a novidade indicada em ATUALIZAÇÃO.
            Regras:
            - Use SOMENTE o texto da atualização e os fatos dados. Nunca invente horário, previsão, causa, \
            protocolo ou compensação que não estejam lá.
            - TEAM_UPDATE: reescreva a informação da equipe de forma clara para o cliente, sem mudar o sentido.
            - ROOT_CAUSE_FIXED: diga que a equipe corrigiu a causa e que a conexão deve voltar nos próximos minutos.
            - CLOSED: diga que o serviço da região foi normalizado, agradeça a paciência e encerre o atendimento.
            Responda apenas com o texto da mensagem, sem aspas e sem assinatura.""";

    private final AnthropicClient client;
    private final String customerModel;
    private final String agentModel;
    private final TemplateCentralWriter fallback;

    public ClaudeCentralWriter(AnthropicClient client, String customerModel, String agentModel,
                               TemplateCentralWriter fallback) {
        this.client = client;
        this.customerModel = customerModel;
        this.agentModel = agentModel;
        this.fallback = fallback;
    }

    @Override
    public Written customerMessage(Persona persona, Facts facts) {
        String perceived;
        if (!facts.offline()) {
            perceived = "a internet está funcionando, mas parece lenta ou instável";
        } else if (facts.noticedBefore()) {
            perceived = "está sem internet e antes recebeu este SMS da operadora: \"" + facts.noticeText() + "\"";
        } else {
            perceived = "ficou sem internet há pouco e não recebeu nenhum aviso";
        }
        var prompt = "Perfil do cliente: " + persona.description() + ".\nSituação percebida: " + perceived + ".";
        var params = MessageCreateParams.builder()
                .model(customerModel)
                .maxTokens(1024L)
                .system(CUSTOMER_SYSTEM)
                .outputConfig(OutputConfig.builder().effort(OutputConfig.Effort.LOW).build())
                .addUserMessage(prompt)
                .build();
        return call(params, () -> fallback.customerMessage(persona, facts));
    }

    @Override
    public Written centralReply(Facts facts, List<Line> history) {
        var conversation = history.stream()
                .map(line -> switch (line.from()) {
                    case "CUSTOMER" -> "Cliente: " + line.text();
                    case "SMS" -> "SMS automático enviado antes: " + line.text();
                    default -> "Central: " + line.text();
                })
                .collect(Collectors.joining("\n"));
        var prompt = """
                FATOS (do sistema SignalX, únicos que você pode usar):
                - Nome do cliente: %s
                - Bairro/área: %s
                - Situação: %s
                - Conexão: %s
                - Ocorrência: %s
                - Causa provável: %s
                - Regiões afetadas: %s
                - Previsão: %s
                - SMS proativo enviado antes do contato: %s

                CONVERSA ATÉ AGORA:
                %s

                Escreva a próxima resposta da central.""".formatted(
                facts.firstName(), facts.area(), facts.situation(),
                facts.offline() ? "offline desde " + (facts.offlineSince() == null ? "há pouco" : TIME.format(facts.offlineSince())) : "online",
                orNone(facts.incidentCode()), orNone(facts.causeLabel()), orNone(facts.incidentAreas()),
                orNone(facts.restorationLabel()),
                facts.noticedBefore() ? "sim, às " + TIME.format(facts.noticeAt()) : "não",
                conversation);
        var params = MessageCreateParams.builder()
                .model(agentModel)
                .maxTokens(4096L)
                .system(CENTRAL_SYSTEM)
                .outputConfig(OutputConfig.builder().effort(OutputConfig.Effort.LOW).build())
                .addUserMessage(prompt)
                .build();
        return call(params, () -> fallback.centralReply(facts, history));
    }

    @Override
    public Written incidentUpdate(Facts facts, UpdateKind kind, String text, List<Line> history) {
        var prompt = """
                FATOS:
                - Nome do cliente: %s
                - Ocorrência: %s
                - Causa provável: %s
                - Regiões afetadas: %s
                ATUALIZAÇÃO (%s): %s

                Escreva a mensagem da central.""".formatted(
                facts.firstName(), orNone(facts.incidentCode()), orNone(facts.causeLabel()),
                orNone(facts.incidentAreas()), kind.name(), orNone(text));
        var params = MessageCreateParams.builder()
                .model(agentModel)
                .maxTokens(2048L)
                .system(UPDATE_SYSTEM)
                .outputConfig(OutputConfig.builder().effort(OutputConfig.Effort.LOW).build())
                .addUserMessage(prompt)
                .build();
        return call(params, () -> fallback.incidentUpdate(facts, kind, text, history));
    }

    @Override
    public boolean ai() {
        return true;
    }

    private Written call(MessageCreateParams params, java.util.function.Supplier<Written> onFailure) {
        try {
            Message response = client.messages().create(params);
            var stop = response.stopReason().map(Object::toString).orElse("");
            if ("refusal".equalsIgnoreCase(stop)) {
                log.warn("Claude declined a central message; using the template");
                return onFailure.get();
            }
            var text = response.content().stream()
                    .flatMap(block -> block.text().stream())
                    .map(TextBlock::text)
                    .collect(Collectors.joining(" "))
                    .trim();
            if (text.isEmpty()) return onFailure.get();
            if (text.length() > MAX_CHARS) text = text.substring(0, MAX_CHARS).trim() + "…";
            return new Written(text, true);
        } catch (RuntimeException exception) {
            log.warn("Claude call failed ({}); using the template", exception.getClass().getSimpleName());
            return onFailure.get();
        }
    }

    private static String orNone(String value) {
        return value == null || value.isBlank() ? "nenhuma" : value;
    }
}
