package com.pemonition.hackathon.signalx.incident;

import com.pemonition.hackathon.signalx.contract.Contract.FaultCause;

/** Customer-facing texts (Portuguese). Support repeats the same text the customer received. */
public final class Messages {
    private Messages() {}

    public static String start(String code, String areas, FaultCause cause) {
        return ("SignalX: identificamos uma falha na rede que afeta a região %s (causa provável: %s). "
                + "Nossa equipe já está trabalhando no reparo e não é necessário abrir chamado nem agendar visita. "
                + "Avisaremos quando o serviço normalizar. Protocolo %s.")
                .formatted(areas, cause.label().toLowerCase(), code);
    }

    public static String resolved(String code, String areas) {
        return ("SignalX: o serviço na região %s foi normalizado. Se a conexão continuar instável, reinicie o "
                + "equipamento ou fale com o atendimento. Protocolo %s.").formatted(areas, code);
    }
}
