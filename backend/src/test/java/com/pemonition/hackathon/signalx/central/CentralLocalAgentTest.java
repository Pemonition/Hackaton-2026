package com.pemonition.hackathon.signalx.central;

import com.pemonition.hackathon.signalx.central.CentralModel.Facts;
import com.pemonition.hackathon.signalx.central.CentralModel.Line;
import com.pemonition.hackathon.signalx.web.CentralController;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Demo-only local agent queue (cap, lease, expiry, double claim) and the line it appends. */
class CentralLocalAgentTest {
    private static final Instant T0 = Instant.parse("2026-12-11T21:00:00Z");

    @Test
    void automaticConversationsAreCappedPerMinuteButManualOnesAlwaysEnter() {
        var queue = new LocalAgentQueue(6);
        for (var n = 0; n < 10; n++) queue.offer("auto-" + n, false, T0);
        assertEquals(6, queue.status(true, T0).pending(), "only 6 automatic per minute");
        assertTrue(queue.offer("manual-1", true, T0), "presenter-typed messages are never rate-limited");
        assertEquals(7, queue.status(true, T0).pending());
        assertTrue(queue.offer("auto-later", false, T0.plusSeconds(61)), "a new minute frees the slots");
    }

    @Test
    void theQueueIsBoundedAndTheOldestUnclaimedItemMakesRoom() {
        var queue = new LocalAgentQueue(0);
        for (var n = 0; n < LocalAgentQueue.MAX_PENDING + 5; n++) queue.offer("m-" + n, true, T0.plusMillis(n));
        var status = queue.status(true, T0.plusSeconds(1));
        assertEquals(LocalAgentQueue.MAX_PENDING, status.pending());
        var first = queue.claim(1, T0.plusSeconds(1));
        assertEquals(List.of("m-5"), first, "the five oldest were evicted");
        assertFalse(queue.offer("auto", false, T0.plusSeconds(1)), "zero automatic per minute");
    }

    @Test
    void sameConversationIsNotQueuedTwice() {
        var queue = new LocalAgentQueue(6);
        assertTrue(queue.offer("c1", false, T0));
        assertTrue(queue.offer("c1", true, T0.plusSeconds(1)));
        assertEquals(1, queue.status(true, T0.plusSeconds(1)).pending());
    }

    @Test
    void aClaimIsLeasedSoTwoBridgesNeverGetTheSameConversation() {
        var queue = new LocalAgentQueue(6);
        queue.offer("c1", true, T0);
        queue.offer("c2", true, T0);
        queue.offer("c3", true, T0);
        var bridgeA = queue.claim(2, T0.plusSeconds(1));
        var bridgeB = queue.claim(3, T0.plusSeconds(2));
        assertEquals(List.of("c1", "c2"), bridgeA);
        assertEquals(List.of("c3"), bridgeB, "leased items are skipped");
        assertEquals(List.of(), queue.claim(3, T0.plusSeconds(3)));
        // The lease of a bridge that died runs out: another one may take the item.
        assertEquals(List.of("c1", "c2", "c3"), queue.claim(3, T0.plusSeconds(62)));
    }

    @Test
    void aReplyIsAcceptedOnceAndCounted() {
        var queue = new LocalAgentQueue(6);
        queue.offer("c1", true, T0);
        queue.claim(1, T0.plusSeconds(1));
        assertTrue(queue.complete("c1", T0.plusSeconds(8)));
        assertFalse(queue.complete("c1", T0.plusSeconds(9)), "a duplicate reply is refused");
        assertFalse(queue.complete("unknown", T0.plusSeconds(9)));
        var status = queue.status(true, T0.plusSeconds(9));
        assertEquals(1, status.replies());
        assertEquals(0, status.pending());
    }

    @Test
    void oldItemsExpireSilentlyBecauseTheTemplateAlreadyAnswered() {
        var queue = new LocalAgentQueue(6);
        queue.offer("c1", true, T0);
        queue.offer("c2", true, T0.plusSeconds(60));
        var later = T0.plus(LocalAgentQueue.EXPIRY).plusSeconds(1);
        assertEquals(List.of("c2"), queue.claim(3, later));
        assertFalse(queue.complete("c1", later), "too late: not written");
        assertEquals(0, queue.status(true, later).replies());
    }

    @Test
    void connectedOnlyWhileABridgePollsRecently() {
        var queue = new LocalAgentQueue(6);
        assertFalse(queue.status(true, T0).connected());
        assertNull(queue.status(true, T0).lastSeenAt());
        queue.claim(3, T0);
        assertTrue(queue.status(true, T0.plusSeconds(5)).connected());
        assertEquals(T0, queue.status(true, T0.plusSeconds(5)).lastSeenAt());
        assertFalse(queue.status(true, T0.plusSeconds(11)).connected());
    }

    @Test
    void theLocalAgentLineIsAppendedAfterTheTemplateReplyAndMarked() {
        var agents = new CentralAgents(new TemplateCentralWriter(), null, 4, 100);
        var facts = new Facts("CLI-00042", "Maria Souza", "Centro", true, T0, "MASSIVE_INCIDENT", "INC-0007",
                "Rompimento de fibra", "Centro", "Previsão de normalização: 15:10", null, null, null);
        var now = Instant.now();
        var conversation = agents.answer(new CentralAgents.Incoming("evt-1", "MANUAL", facts, UUID.randomUUID(), now,
                now, "minha internet caiu", false), false);
        var before = agents.snapshot(null, 10).stats().aiMessages();

        assertTrue(agents.appendLocalAgent(conversation.id(), "Maria, sabemos da falha e a equipe já está trabalhando."));
        assertFalse(agents.appendLocalAgent("gone", "x"));

        var lines = agents.conversation(conversation.id()).lines();
        assertEquals(3, lines.size(), "customer, template reply, local agent");
        assertNull(lines.get(1).source(), "the instant template reply is unchanged");
        var last = lines.getLast();
        assertEquals("CENTRAL", last.from());
        assertEquals(Line.LOCAL_AGENT, last.source());
        assertTrue(last.ai());
        assertEquals(before + 1, agents.snapshot(null, 10).stats().aiMessages());
    }

    @Test
    void replyTextIsCleanedOfControlCharacters() {
        assertEquals("Olá Maria, estamos cuidando disso.",
                CentralController.cleanLocalAgentText(
                        "  Olá\u0000 Maria,\n\testamos\u0007 cuidando disso.\r\n"));
        assertEquals("", CentralController.cleanLocalAgentText("\u0001\n "));
    }
}
