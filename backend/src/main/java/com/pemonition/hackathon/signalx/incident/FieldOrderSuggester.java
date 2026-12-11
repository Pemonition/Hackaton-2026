package com.pemonition.hackathon.signalx.incident;

import com.pemonition.hackathon.signalx.contract.Contract.FaultCause;

/**
 * Suggests the single field order of a mass incident from what the detector already knows: the probable cause
 * picks the crew and the root node (or the affected area, for power outages) picks where to send it.
 * Deterministic and pure, so customers of the incident never generate one visit each.
 */
public final class FieldOrderSuggester {
    private FieldOrderSuggester() {}

    /**
     * @param team     crew to dispatch (Portuguese)
     * @param location where to send it: root node or area
     * @param reason   why this crew, in one short sentence
     */
    public record FieldOrder(String team, String location, String reason) {
        /** Timeline line written when the incident opens. */
        public String timelineMessage() {
            return "Ordem de campo sugerida: %s → %s.".formatted(team, location);
        }
    }

    public static FieldOrder suggest(FaultCause cause, String rootNodeType, String rootNodeId, String rootNodeName,
                                     String areaNames) {
        var node = describeNode(rootNodeType, rootNodeId, rootNodeName);
        var area = areaNames == null || areaNames.isBlank() ? node : "área " + areaNames;
        return switch (cause == null ? FaultCause.UNKNOWN : cause) {
            case FIBER_CUT -> new FieldOrder("Equipe de fibra", "trecho de fibra de " + node,
                    "Perda de sinal óptico (LOS) nos clientes abaixo do nó: provável rompimento de fibra.");
            case POWER_OUTAGE -> new FieldOrder("Concessionária de energia", area,
                    "Equipamentos dos clientes desligaram por falta de energia (dying gasp): acionar a concessionária.");
            case EQUIPMENT_FAILURE -> new FieldOrder("Equipe de equipamentos", node,
                    "Alarme de equipamento no nó: troca ou reinício do equipamento.");
            case UNKNOWN -> new FieldOrder("Equipe de campo (diagnóstico)", node,
                    "Causa indeterminada: inspecionar o nó raiz antes de escalar.");
        };
    }

    private static String describeNode(String type, String id, String name) {
        var label = name == null || name.isBlank() ? (type == null ? "nó" : type) : name;
        return id == null || id.isBlank() || id.equals(label) ? label : "%s (%s)".formatted(label, id);
    }
}
