package com.pemonition.hackathon.signalx.central;

import com.pemonition.hackathon.signalx.central.CentralModel.Conversation;
import com.pemonition.hackathon.signalx.central.CentralModel.Facts;
import com.pemonition.hackathon.signalx.central.CentralModel.Line;
import com.pemonition.hackathon.signalx.central.CentralModel.Persona;
import com.pemonition.hackathon.signalx.central.CentralModel.UpdateKind;
import com.pemonition.hackathon.signalx.central.CentralModel.Written;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.HashSet;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicInteger;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class CentralAgentsTest {
    private static final UUID INCIDENT = UUID.fromString("00000000-0000-0000-0000-000000000007");
    private static final UUID OTHER = UUID.fromString("00000000-0000-0000-0000-000000000008");

    /** Stand-in for Claude: counts calls and marks its texts as AI. */
    private static final class FakeAi implements CentralWriter {
        final AtomicInteger calls = new AtomicInteger();

        @Override
        public Written customerMessage(Persona persona, Facts facts) {
            calls.incrementAndGet();
            return new Written("(IA) cliente", true);
        }

        @Override
        public Written centralReply(Facts facts, List<Line> history) {
            calls.incrementAndGet();
            return new Written("(IA) central", true);
        }

        @Override
        public Written incidentUpdate(Facts facts, UpdateKind kind, String text, List<Line> history) {
            calls.incrementAndGet();
            return new Written("(IA) " + kind, true);
        }

        @Override
        public boolean ai() {
            return true;
        }
    }

    private static Facts massive(int n, String code) {
        return new Facts("CLI-%05d".formatted(n), "Cliente%d Silva".formatted(n), "Centro", true,
                Instant.now().minusSeconds(30), "MASSIVE_INCIDENT", code, "Rompimento de fibra", "Centro, Velha",
                "Previsão de normalização: 15:10", null, null, "Equipe de fibra");
    }

    private static CentralAgents.Incoming incoming(int n, Facts facts, UUID incidentId) {
        var now = Instant.now();
        return new CentralAgents.Incoming("evt-" + n, "AUTO", facts, incidentId, now.minusSeconds(6), now, null, true);
    }

    private static Conversation find(CentralAgents agents, String customerId) {
        return agents.snapshot(null, 10_000).conversations().stream()
                .filter(conversation -> conversation.facts().customerId().equals(customerId))
                .findFirst().orElseThrow();
    }

    @Test
    void templateRepliesAreVariedButDeterministicPerCustomer() {
        var writer = new TemplateCentralWriter();
        var texts = new HashSet<String>();
        for (var n = 1; n <= 60; n++) {
            var facts = massive(n, "INC-0007");
            var reply = writer.centralReply(facts, List.of()).text();
            assertEquals(reply, writer.centralReply(facts, List.of()).text(), "same customer, same wording");
            assertTrue(reply.contains("INC-0007"), reply);
            assertTrue(reply.contains("Previsão de normalização: 15:10"), reply);
            assertTrue(reply.contains("rompimento de fibra"), reply);
            assertTrue(reply.contains("equipe de fibra já foi acionada"), reply);
            assertTrue(reply.contains("Cliente" + n), reply);
            assertFalse(reply.contains("  "), reply);
            texts.add(reply.replace("Cliente" + n, "X"));
        }
        assertEquals(4, texts.size(), "all four massive-incident variants are used");

        var updates = new HashSet<String>();
        for (var n = 1; n <= 30; n++) {
            var facts = massive(n, "INC-0007");
            for (var kind : UpdateKind.values()) {
                var text = writer.incidentUpdate(facts, kind, "equipe chegou ao local  do rompimento", List.of()).text();
                assertTrue(text.contains("INC-0007"), text);
                assertFalse(text.contains("  "), text);
                if (kind == UpdateKind.TEAM_UPDATE) {
                    assertTrue(text.contains("Equipe chegou ao local do rompimento."), text);
                }
                updates.add(kind + text.replace("Cliente" + n, "X"));
            }
        }
        assertEquals(9, updates.size(), "three variants per update kind");
    }

    @Test
    void everyContactIsAnsweredEvenWhenTheAiLimitIsReached() {
        var ai = new FakeAi();
        var agents = new CentralAgents(new TemplateCentralWriter(), ai, 4, 2000);
        agents.queued(216);
        for (var n = 1; n <= 216; n++) {
            agents.answer(incoming(n, massive(n, "INC-0007"), INCIDENT), agents.takeAiSlot(Instant.now()));
        }
        var snapshot = agents.snapshot(null, 48);
        var stats = snapshot.stats();
        assertEquals(216, stats.conversations());
        assertEquals(216, stats.answered());
        assertEquals(4, stats.aiConversations());
        assertEquals(212, stats.templateConversations());
        assertEquals(0, stats.skippedByLimit());
        assertEquals(0, stats.queueWaiting());
        assertEquals(216, stats.openConversations());
        assertEquals(8, ai.calls.get(), "AI writes only the 4 slotted conversations (customer + reply)");
        assertTrue(stats.avgFirstResponseSeconds() != null && stats.avgFirstResponseSeconds() >= 0);
        assertTrue(stats.maxFirstResponseSeconds() >= stats.avgFirstResponseSeconds());
        assertTrue(stats.avgSinceContactSeconds() >= 6);
        assertEquals(48, snapshot.conversations().size(), "the feed shows a bounded page");
        assertEquals(216, snapshot.kept());
        assertEquals(216, snapshot.incidents().getFirst().openConversations());
        for (var conversation : agents.snapshot(null, 10_000).conversations()) {
            assertEquals("CENTRAL", conversation.lines().getLast().from(), "every customer got a reply");
        }
    }

    @Test
    void withoutAiNoSlotIsEverGranted() {
        var agents = new CentralAgents(new TemplateCentralWriter(), null, 4, 100);
        assertFalse(agents.takeAiSlot(Instant.now()));
        assertFalse(agents.aiAvailable());
    }

    @Test
    void memoryIsBoundedButCountersCoverEveryone() {
        var agents = new CentralAgents(new TemplateCentralWriter(), null, 4, 10);
        for (var n = 1; n <= 30; n++) agents.answer(incoming(n, massive(n, "INC-0007"), INCIDENT), false);
        var snapshot = agents.snapshot(null, 48);
        assertEquals(10, snapshot.kept());
        assertEquals(10, snapshot.conversations().size());
        assertEquals(30, snapshot.stats().conversations());
        assertEquals("CLI-00030", snapshot.conversations().getFirst().facts().customerId(), "newest first");
    }

    @Test
    void teamUpdateIsRelayedToEveryOpenConversationOfTheIncidentOnly() {
        var agents = new CentralAgents(new TemplateCentralWriter(), null, 4, 2000);
        for (var n = 1; n <= 50; n++) agents.answer(incoming(n, massive(n, "INC-0007"), INCIDENT), false);
        for (var n = 51; n <= 55; n++) agents.answer(incoming(n, massive(n, "INC-0008"), OTHER), false);

        var informed = agents.relay(INCIDENT, UpdateKind.TEAM_UPDATE, "a equipe já está no local", Runnable::run);

        assertEquals(50, informed);
        for (var n = 1; n <= 50; n++) {
            var last = find(agents, "CLI-%05d".formatted(n)).lines().getLast();
            assertEquals("CENTRAL", last.from());
            assertTrue(last.text().contains("A equipe já está no local."), last.text());
        }
        for (var n = 51; n <= 55; n++) {
            assertFalse(find(agents, "CLI-%05d".formatted(n)).lines().getLast().text().contains("no local"));
        }
        var stats = agents.snapshot(null, 48).stats();
        assertEquals(50, stats.updatesRelayed());
        assertEquals(1, stats.teamUpdates());
        var desk = agents.snapshot(INCIDENT, 48);
        assertTrue(desk.conversations().stream().allMatch(c -> INCIDENT.equals(c.incidentId())));
        var view = desk.incidents().stream().filter(i -> i.incidentId().equals(INCIDENT)).findFirst().orElseThrow();
        assertEquals("a equipe já está no local", view.lastUpdate());
        assertEquals(50, view.updatesRelayed());
    }

    @Test
    void aiRelaysStayWithinTheLimitAndRunOnTheExecutor() {
        var ai = new FakeAi();
        var agents = new CentralAgents(new TemplateCentralWriter(), ai, 3, 2000);
        for (var n = 1; n <= 20; n++) agents.answer(incoming(n, massive(n, "INC-0007"), INCIDENT), false);
        var queued = new java.util.ArrayList<Runnable>();
        assertEquals(20, agents.relay(INCIDENT, UpdateKind.TEAM_UPDATE, "nova previsão: 16h", queued::add));
        assertEquals(3, queued.size(), "only the AI slots go to the executor");
        queued.forEach(Runnable::run);
        assertEquals(3, ai.calls.get());
        assertEquals(20, agents.snapshot(null, 48).stats().updatesRelayed());
    }

    @Test
    void rootCauseFixedAndNormalizationReachOpenChatsAndCloseThem() {
        var agents = new CentralAgents(new TemplateCentralWriter(), null, 4, 2000);
        for (var n = 1; n <= 10; n++) agents.answer(incoming(n, massive(n, "INC-0007"), INCIDENT), false);
        agents.answer(incoming(99, massive(99, "INC-0008"), OTHER), false);

        assertEquals(10, agents.relay(INCIDENT, UpdateKind.ROOT_CAUSE_FIXED, null, Runnable::run));
        // A customer writing after the fix hears about it right away.
        var late = agents.answer(incoming(11, massive(11, "INC-0007"), INCIDENT), false);
        assertTrue(late.lines().getLast().text().contains("INC-0007"));
        assertNotEquals(late.lines().get(late.lines().size() - 2).text(), late.lines().getLast().text());

        assertEquals(11, agents.relay(INCIDENT, UpdateKind.CLOSED, null, Runnable::run));
        var snapshot = agents.snapshot(null, 48);
        assertEquals(11, snapshot.stats().closedConversations());
        assertEquals(1, snapshot.stats().openConversations());
        assertEquals(0, agents.openCount(INCIDENT));
        assertTrue(find(agents, "CLI-00001").lines().getLast().text().contains("INC-0007"));
        var view = snapshot.incidents().stream().filter(i -> i.incidentId().equals(INCIDENT)).findFirst().orElseThrow();
        assertEquals("CLOSED", view.status());
        assertEquals(11, view.closedConversations());

        // A closed conversation is not reopened: writing again starts a new one.
        agents.answer(incoming(1001, massive(1, "INC-0007"), null), false);
        assertEquals(13, agents.snapshot(null, 48).stats().conversations());
    }

    @Test
    void aCustomerWritingAgainContinuesTheOpenConversation() {
        var agents = new CentralAgents(new TemplateCentralWriter(), null, 4, 2000);
        var first = agents.answer(incoming(1, massive(1, "INC-0007"), INCIDENT), false);
        var second = agents.answer(incoming(2, massive(1, "INC-0007"), INCIDENT), false);
        assertEquals(first.id(), second.id());
        assertEquals(4, second.lines().size());
        var stats = agents.snapshot(null, 48).stats();
        assertEquals(1, stats.conversations());
        assertEquals(2, stats.answered());
    }

    @Test
    void mergedIncidentKeepsItsChatsUnderTheNewIncident() {
        var agents = new CentralAgents(new TemplateCentralWriter(), null, 4, 2000);
        for (var n = 1; n <= 3; n++) agents.answer(incoming(n, massive(n, "INC-0008"), OTHER), false);
        agents.merge(OTHER, INCIDENT);
        assertEquals(3, agents.openCount(INCIDENT));
        assertEquals(3, agents.relay(INCIDENT, UpdateKind.TEAM_UPDATE, "teste", Runnable::run));
    }

    @Test
    void operatorTextBecomesASentence() {
        assertEquals("Equipe no local.", TemplateCentralWriter.sentence("  equipe   no local "));
        assertEquals("Volta às 16h!", TemplateCentralWriter.sentence("volta às 16h!"));
        assertEquals("texto", CentralService.stripPrefix(CentralService.TEAM_UPDATE_PREFIX + "texto"));
    }
}
