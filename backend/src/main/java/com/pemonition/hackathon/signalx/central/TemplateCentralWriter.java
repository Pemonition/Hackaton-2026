package com.pemonition.hackathon.signalx.central;

import com.pemonition.hackathon.signalx.central.CentralModel.Facts;
import com.pemonition.hackathon.signalx.central.CentralModel.Line;
import com.pemonition.hackathon.signalx.central.CentralModel.Persona;
import com.pemonition.hackathon.signalx.central.CentralModel.Written;

import java.util.List;

/** Fixed messages: used when AI is off, has no key, or a Claude call fails. No cost, no external calls. */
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

    @Override
    public Written centralReply(Facts facts, List<Line> history) {
        var greeting = facts.firstName().isBlank() ? "Olá!" : "Olá, " + facts.firstName() + "!";
        return new Written(switch (facts.situation()) {
            case "MASSIVE_INCIDENT" -> "%s Identificamos uma falha (%s) que afeta a região %s, ocorrência %s. Nossa equipe já está trabalhando. %s Não precisa abrir chamado: avisaremos por SMS quando normalizar."
                    .formatted(greeting, lower(facts.causeLabel()), facts.incidentAreas(), facts.incidentCode(),
                            facts.restorationLabel() == null ? "" : facts.restorationLabel()).replace("  ", " ");
            case "ISOLATED_OUTAGE" -> greeting + " Verifiquei a rede da sua região e está tudo normal, então o problema parece estar no seu equipamento. Desligue o roteador da tomada por 30 segundos e ligue de novo. Se não voltar em 5 minutos, abro um chamado técnico para você.";
            case "UNDER_ANALYSIS" -> greeting + " Sua conexão caiu há poucos instantes e estamos analisando a rede da sua região agora. Te aviso por aqui em alguns minutos.";
            default -> greeting + " Sua conexão aparece funcionando normalmente agora. Se estiver lenta ou instável, reinicie o roteador; se continuar, me conte o que acontece.";
        }, false);
    }

    @Override
    public boolean ai() {
        return false;
    }

    private static String lower(String value) {
        return value == null || value.isEmpty() ? "em análise" : Character.toLowerCase(value.charAt(0)) + value.substring(1);
    }
}
