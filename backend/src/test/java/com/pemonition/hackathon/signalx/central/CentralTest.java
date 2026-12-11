package com.pemonition.hackathon.signalx.central;

import com.pemonition.hackathon.signalx.central.CentralModel.Facts;
import com.pemonition.hackathon.signalx.central.CentralModel.Persona;
import com.pemonition.hackathon.signalx.incident.RestorationEstimator;
import com.pemonition.hackathon.signalx.web.SupportController;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

class CentralTest {
    private static final Instant OPENED = Instant.parse("2026-12-11T18:00:00Z");

    private static SupportController.CustomerLookup lookup(String situation, boolean withIncident,
                                                           List<SupportController.Notice> notices) {
        var incident = withIncident
                ? new SupportController.ActiveIncidentRef(UUID.randomUUID(), "INC-0007", "Rompimento de fibra",
                "Centro, Velha", OPENED)
                : null;
        var estimate = withIncident
                ? new RestorationEstimator.Estimate(OPENED.plusSeconds(600), 300, false,
                RestorationEstimator.Basis.HISTORY, 5, "Previsão de normalização: 15:10")
                : null;
        return new SupportController.CustomerLookup("CLI-00042", "Maria Souza", "(47) 0000-0000", "Centro",
                "CTO-1", "PON-1", "OLT-1", true, "LOS", OPENED, situation, incident, "", notices, estimate);
    }

    @Test
    void massiveReplyUsesOnlySystemFacts() {
        var facts = CentralService.facts(lookup("MASSIVE_INCIDENT", true, List.of()), OPENED.plusSeconds(60));
        var reply = new TemplateCentralWriter().centralReply(facts, List.of()).text();
        assertTrue(reply.contains("Maria"), reply);
        assertTrue(reply.contains("INC-0007"), reply);
        assertTrue(reply.contains("Previsão de normalização: 15:10"), reply);
        assertTrue(reply.contains("rompimento de fibra"), reply);
        assertFalse(reply.contains("  "), reply);
    }

    @Test
    void isolatedReplyDoesNotMentionAnIncident() {
        var facts = CentralService.facts(lookup("ISOLATED_OUTAGE", false, List.of()), OPENED);
        var reply = new TemplateCentralWriter().centralReply(facts, List.of()).text();
        assertTrue(reply.contains("roteador"), reply);
        assertFalse(reply.contains("INC-"), reply);
        assertNull(facts.incidentCode());
    }

    @Test
    void onlyTheStartNoticeOfTheCurrentIncidentCountsAsReceived() {
        var old = new SupportController.Notice("START", "SMS", "Falha antiga", OPENED.minusSeconds(3600));
        var current = new SupportController.Notice("START", "SMS", "Falha atual", OPENED.plusSeconds(30));
        var later = new SupportController.Notice("START", "SMS", "Depois do contato", OPENED.plusSeconds(300));
        var notices = List.of(later, current, old); // newest first, like the support lookup

        var facts = CentralService.facts(lookup("MASSIVE_INCIDENT", true, notices), OPENED.plusSeconds(120));
        assertEquals("Falha atual", facts.noticeText());

        var before = CentralService.facts(lookup("MASSIVE_INCIDENT", true, notices), OPENED.plusSeconds(10));
        assertFalse(before.noticedBefore());

        var isolated = CentralService.facts(lookup("ISOLATED_OUTAGE", false, notices), OPENED.plusSeconds(120));
        assertFalse(isolated.noticedBefore());
    }

    @Test
    void customerTemplateDependsOnTheNotice() {
        var writer = new TemplateCentralWriter();
        var noticed = new Facts("CLI-1", "Ana", "Centro", true, OPENED, "MASSIVE_INCIDENT", "INC-1", "Falta de energia",
                "Centro", "Previsão", "SMS", OPENED, null);
        var unnoticed = new Facts("CLI-1", "Ana", "Centro", true, OPENED, "UNDER_ANALYSIS", null, null, null, null,
                null, null, null);
        for (var persona : Persona.values()) {
            var withSms = writer.customerMessage(persona, noticed).text().toLowerCase();
            assertTrue(withSms.contains("sms") || withSms.contains("aviso") || withSms.contains("mensagem"), withSms);
            assertFalse(writer.customerMessage(persona, unnoticed).text().isBlank());
        }
    }

    @Test
    void personaIsStablePerCustomer() {
        assertEquals(Persona.of("cli-00042"), Persona.of("CLI-00042"));
        assertEquals("Maria", new Facts("C", "Maria Souza", null, false, null, "ONLINE", null, null, null, null, null,
                null, null).firstName());
    }
}
