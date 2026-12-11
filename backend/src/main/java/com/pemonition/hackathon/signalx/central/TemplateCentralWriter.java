package com.pemonition.hackathon.signalx.central;

import com.pemonition.hackathon.signalx.central.CentralModel.Facts;
import com.pemonition.hackathon.signalx.central.CentralModel.Line;
import com.pemonition.hackathon.signalx.central.CentralModel.Persona;
import com.pemonition.hackathon.signalx.central.CentralModel.UpdateKind;
import com.pemonition.hackathon.signalx.central.CentralModel.Written;

import java.util.List;
import java.util.Locale;

/**
 * Fixed messages: used when AI is off, has no key, a Claude call fails, or the AI slots of the minute are taken.
 * No cost, no external calls. Each situation has a few humane variants; the variant is chosen from the customer
 * id, so the same customer always reads the same voice and a peak of hundreds of chats does not look robotic.
 */
public class TemplateCentralWriter implements CentralWriter {

    @Override
    public Written customerMessage(Persona persona, Facts facts) {
        if (!facts.offline()) {
            return new Written(switch (persona) {
                case GAMER -> "mano a net tá travando muito no jogo, ping lá em cima 😤";
                case SHOP -> "Bom dia, a internet está muito lenta aqui na padaria, a maquininha demora para passar.";
                default -> "Oi, minha internet está lenta e caindo de vez em quando. Podem verificar?";
            }, false);
        }
        if (facts.noticedBefore()) {
            return new Written(switch (persona) {
                case RETIREE -> "boa tarde recebi a mensagem de vocês sobre a falha quando volta a internet";
                case GAMER -> "vi o sms de vcs, mas tem previsão? tô no meio de um campeonato 😩";
                case SHOP -> "Recebi o aviso de vocês. Preciso saber se volta logo, estou sem maquininha.";
                case REMOTE_WORKER -> "Recebi o SMS. Tenho reunião em 10 minutos, tem previsão de volta?";
                case STUDENT -> "Recebi o aviso, mas preciso entregar uma prova online hoje. Quando volta?";
                case FAMILY -> "Recebi o SMS de vocês. As crianças estão perguntando, quando volta?";
            }, false);
        }
        return new Written(switch (persona) {
            case RETIREE -> "boa tarde minha internet parou de funcionar o que eu faço";
            case GAMER -> "caiu tudo aqui do nada, a luz do modem tá vermelha 😡";
            case SHOP -> "Bom dia, estou sem internet na padaria e a maquininha de cartão parou.";
            case REMOTE_WORKER -> "Olá, fiquei sem internet agora e tenho uma reunião daqui a pouco. Podem ajudar?";
            case STUDENT -> "Oi, minha internet caiu e tenho prova online hoje. O que aconteceu?";
            case FAMILY -> "Oi, a internet aqui de casa caiu, a TV parou no meio do desenho.";
        }, false);
    }

    /** The same customer writing again in an open conversation. */
    public Written followUp(Persona persona) {
        return new Written(switch (persona) {
            case RETIREE -> "boa tarde de novo ainda estou sem internet alguma novidade";
            case GAMER -> "e aí, alguma novidade? ainda tá tudo fora aqui 😩";
            case SHOP -> "Alguma novidade? Continuo sem maquininha aqui na padaria.";
            case REMOTE_WORKER -> "Alguma atualização? Ainda estou sem conexão.";
            case STUDENT -> "Oi de novo, ainda sem internet. Tem novidade?";
            case FAMILY -> "Ainda sem internet aqui em casa. Já tem previsão?";
        }, false);
    }

    @Override
    public Written centralReply(Facts facts, List<Line> history) {
        var name = facts.firstName();
        var v = variant(facts.customerId(), 4);
        var text = switch (facts.situation()) {
            case "MASSIVE_INCIDENT" -> massive(facts, name, v);
            case "ISOLATED_OUTAGE" -> switch (v % 3) {
                case 0 -> greeting(name, 0) + " Verifiquei a rede da sua região e está tudo normal, então o problema parece estar no seu equipamento. Desligue o roteador da tomada por 30 segundos e ligue de novo. Se não voltar em 5 minutos, abro um chamado técnico para você.";
                case 1 -> greeting(name, 1) + " Olhei aqui e a rede do seu bairro está funcionando bem, então deve ser algo no seu equipamento. Pode tirar o roteador da tomada, esperar uns 30 segundos e ligar de novo? Se em 5 minutos não voltar, eu mesma abro o chamado técnico.";
                default -> greeting(name, 3) + " A rede da sua região está normal, por isso suspeito do roteador. Desligue-o da tomada por 30 segundos e ligue novamente. Se a luz continuar vermelha depois de 5 minutos, me avise que já agendo um técnico.";
            };
            case "UNDER_ANALYSIS" -> switch (v % 2) {
                case 0 -> greeting(name, 0) + " Sua conexão caiu há poucos instantes e estamos analisando a rede da sua região agora. Te aviso por aqui em alguns minutos.";
                default -> greeting(name, 1) + " Já vi que sua conexão caiu agora há pouco. Estamos verificando a rede da sua região neste momento e eu volto aqui com novidades em alguns minutos.";
            };
            default -> switch (v % 2) {
                case 0 -> greeting(name, 0) + " Sua conexão aparece funcionando normalmente agora. Se estiver lenta ou instável, reinicie o roteador; se continuar, me conte o que acontece.";
                default -> greeting(name, 1) + " Por aqui sua conexão está ativa e sem falhas na região. Se estiver lenta, vale reiniciar o roteador; se não melhorar, me conte o que está acontecendo.";
            };
        };
        return new Written(tidy(text), false);
    }

    private static String massive(Facts facts, String name, int v) {
        var cause = lower(facts.causeLabel());
        var areas = facts.incidentAreas() == null || facts.incidentAreas().isBlank() ? "sua região" : facts.incidentAreas();
        var code = facts.incidentCode();
        var restoration = facts.restorationLabel() == null ? "" : facts.restorationLabel();
        var field = facts.fieldTeam() == null || facts.fieldTeam().isBlank() ? ""
                : "A " + lowerFirst(facts.fieldTeam()) + " já foi acionada.";
        var sms = facts.noticedBefore() ? "Vi que o nosso aviso por SMS já chegou até você." : "";
        return switch (v) {
            case 0 -> "%s %s Identificamos uma falha (%s) que afeta a região %s, ocorrência %s. Nossa equipe já está trabalhando. %s %s Não precisa abrir chamado: avisaremos por SMS quando normalizar."
                    .formatted(greeting(name, 0), sms, cause, areas, code, field, restoration);
            case 1 -> "%s Sinto muito pelo transtorno. %s Sua internet caiu por uma falha já identificada em %s (%s), registrada como ocorrência %s, e o reparo está em andamento. %s %s Você não precisa fazer nada: te avisamos assim que a conexão voltar."
                    .formatted(greeting(name, 1), sms, areas, cause, code, field, restoration);
            case 2 -> "%s %s A queda que você está vendo é de uma falha conhecida na região (%s, ocorrência %s), não do seu equipamento. %s %s Pode deixar que eu te aviso por aqui quando normalizar."
                    .formatted(greeting(name, 2), sms, cause, code, field, restoration);
            default -> "%s Entendo a urgência. %s A falha em %s já está identificada: %s, ocorrência %s. %s %s Não precisa reiniciar o roteador nem abrir chamado; avisamos assim que normalizar."
                    .formatted(greeting(name, 3), sms, areas, cause, code, field, restoration);
        };
    }

    @Override
    public Written incidentUpdate(Facts facts, UpdateKind kind, String text, List<Line> history) {
        var name = facts.firstName();
        var code = facts.incidentCode() == null ? "da sua região" : facts.incidentCode();
        var v = variant(facts.customerId(), 3);
        var message = switch (kind) {
            case TEAM_UPDATE -> {
                var update = sentence(text);
                yield switch (v) {
                    case 0 -> "%s, uma atualização da equipe técnica sobre a ocorrência %s: %s Sigo acompanhando e te aviso por aqui."
                            .formatted(nameOr(name, "Olá"), code, update);
                    case 1 -> "Novidade sobre a falha %s%s: %s Qualquer mudança eu te conto na hora."
                            .formatted(code, name.isBlank() ? "" : ", " + name, update);
                    default -> "Passando para te atualizar%s. A equipe que está no reparo da ocorrência %s informou: %s"
                            .formatted(name.isBlank() ? "" : ", " + name, code, update);
                };
            }
            case ROOT_CAUSE_FIXED -> switch (v) {
                case 0 -> "Boa notícia%s! A equipe de campo corrigiu a causa da falha (%s). Sua conexão deve voltar nos próximos minutos; se a luz do roteador continuar vermelha, desligue e ligue de novo."
                        .formatted(name.isBlank() ? "" : ", " + name, code);
                case 1 -> "%s, o reparo da ocorrência %s foi concluído pela nossa equipe. O sinal está sendo restabelecido na região e em instantes você deve estar online de novo."
                        .formatted(nameOr(name, "Olá"), code);
                default -> "Atualização: a causa da falha (%s) já foi resolvida pela equipe técnica. A internet deve voltar aos poucos nos próximos minutos. Obrigada pela paciência%s!"
                        .formatted(code, name.isBlank() ? "" : ", " + name);
            };
            case CLOSED -> switch (v) {
                case 0 -> "%s, sua região está normalizada e a ocorrência %s foi encerrada. Obrigada pela paciência! Se algo não estiver certo, é só responder aqui."
                        .formatted(nameOr(name, "Olá"), code);
                case 1 -> "Tudo certo por aí%s? A falha %s foi resolvida e o serviço está normalizado. Vou encerrar este atendimento, mas qualquer coisa estamos aqui."
                        .formatted(name.isBlank() ? "" : ", " + name, code);
                default -> "Serviço normalizado na sua região (ocorrência %s). Obrigada por esperar com a gente%s! Este atendimento foi encerrado."
                        .formatted(code, name.isBlank() ? "" : ", " + name);
            };
        };
        return new Written(tidy(message), false);
    }

    @Override
    public boolean ai() {
        return false;
    }

    /** Deterministic variant for a customer: the same id always picks the same wording. */
    static int variant(String customerId, int count) {
        var key = (customerId == null ? "" : customerId.toUpperCase(Locale.ROOT)) + "#central";
        return Math.floorMod(key.hashCode(), count);
    }

    private static String greeting(String name, int style) {
        if (name == null || name.isBlank()) {
            return switch (style) {
                case 1 -> "Oi, tudo bem?";
                case 2 -> "Obrigada por avisar!";
                default -> "Olá!";
            };
        }
        return switch (style) {
            case 1 -> "Oi, " + name + ", tudo bem?";
            case 2 -> name + ", obrigada por avisar!";
            default -> "Olá, " + name + "!";
        };
    }

    private static String nameOr(String name, String fallback) {
        return name == null || name.isBlank() ? fallback : name;
    }

    /** The operator's text as a sentence: trimmed and ending with punctuation. */
    static String sentence(String text) {
        var value = text == null ? "" : text.strip().replaceAll("\\s+", " ");
        if (value.isEmpty()) return "";
        value = Character.toUpperCase(value.charAt(0)) + value.substring(1);
        var last = value.charAt(value.length() - 1);
        return last == '.' || last == '!' || last == '?' ? value : value + ".";
    }

    static String tidy(String text) {
        return text.replaceAll("\\s{2,}", " ").strip();
    }

    private static String lower(String value) {
        return value == null || value.isEmpty() ? "em análise" : lowerFirst(value);
    }

    private static String lowerFirst(String value) {
        return Character.toLowerCase(value.charAt(0)) + value.substring(1);
    }
}
