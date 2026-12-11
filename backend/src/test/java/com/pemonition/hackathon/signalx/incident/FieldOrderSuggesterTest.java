package com.pemonition.hackathon.signalx.incident;

import com.pemonition.hackathon.signalx.contract.Contract.FaultCause;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;

class FieldOrderSuggesterTest {

    @Test
    void fiberCutSendsTheFiberCrewToTheRootNodeSection() {
        var order = FieldOrderSuggester.suggest(FaultCause.FIBER_CUT, "PON", "olt-01-pon-02", "Porta PON 01/02", "Centro");

        assertEquals("Equipe de fibra", order.team());
        assertEquals("trecho de fibra de Porta PON 01/02 (olt-01-pon-02)", order.location());
        assertFalse(order.reason().isBlank());
    }

    @Test
    void powerOutageCallsTheUtilityForTheAffectedArea() {
        var order = FieldOrderSuggester.suggest(FaultCause.POWER_OUTAGE, "CTO", "cto-1", "CTO 01-02-03", "Centro, Vila Nova");

        assertEquals("Concessionária de energia", order.team());
        assertEquals("área Centro, Vila Nova", order.location());
    }

    @Test
    void powerOutageWithoutAreaFallsBackToTheNode() {
        var order = FieldOrderSuggester.suggest(FaultCause.POWER_OUTAGE, "OLT", "olt-01", "OLT 01", " ");

        assertEquals("OLT 01 (olt-01)", order.location());
    }

    @Test
    void equipmentFailureSendsTheEquipmentCrewToTheNode() {
        var order = FieldOrderSuggester.suggest(FaultCause.EQUIPMENT_FAILURE, "OLT", "olt-01", "OLT 01", "Centro");

        assertEquals("Equipe de equipamentos", order.team());
        assertEquals("OLT 01 (olt-01)", order.location());
    }

    @Test
    void unknownCauseSendsADiagnosisCrew() {
        var order = FieldOrderSuggester.suggest(FaultCause.UNKNOWN, "CTO", "cto-1", "CTO 01-02-03", "Centro");
        var missingCause = FieldOrderSuggester.suggest(null, "CTO", "cto-1", "CTO 01-02-03", "Centro");

        assertEquals("Equipe de campo (diagnóstico)", order.team());
        assertEquals(order, missingCause);
    }

    @Test
    void everyCauseHasOneOrder() {
        for (var cause : FaultCause.values()) {
            var order = FieldOrderSuggester.suggest(cause, "OLT", "olt-01", "OLT 01", "Centro");
            assertFalse(order.team().isBlank(), cause.name());
            assertFalse(order.location().isBlank(), cause.name());
        }
    }

    @Test
    void timelineMessageNamesTeamAndLocation() {
        var order = FieldOrderSuggester.suggest(FaultCause.EQUIPMENT_FAILURE, "OLT", "olt-01", "OLT 01", "Centro");

        assertEquals("Ordem de campo sugerida: Equipe de equipamentos → OLT 01 (olt-01).", order.timelineMessage());
    }
}
