package com.pemonition.hackathon.signalx.triage;

import com.pemonition.hackathon.signalx.SignalxProperties;
import com.pemonition.hackathon.signalx.topology.Topology;
import com.pemonition.hackathon.signalx.triage.TriageJudge.Fault;
import com.pemonition.hackathon.signalx.triage.TriageJudge.Ticket;
import com.pemonition.hackathon.signalx.triage.TriageJudge.Verdict;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;

class TriageJudgeTest {
    private final Topology topology = Topology.generate(new SignalxProperties(2026, 3, 8, 8, 16, "memory", null, null));
    private final TriageJudge judge = new TriageJudge(topology);
    private final Instant start = Instant.parse("2026-12-11T19:00:00Z");

    private final Topology.Node pon = topology.nodes(Topology.NodeType.PON).getFirst();
    private final Topology.Node otherPon = topology.nodes(Topology.NodeType.PON).getLast();
    private final String inside = pon.customerIds().getFirst();
    private final String outside = otherPon.customerIds().getFirst();
    private final List<Fault> faults = List.of(new Fault(pon.id(), start, null));

    @Test
    void ticketGroupedUnderTheFaultThatHitTheCustomerIsCorrect() {
        var ticket = new Ticket(inside, start.plusSeconds(30), "AFTER_NOTICE", pon.id());
        assertEquals(Verdict.CORRECT_GROUP, judge.judge(ticket, faults, start.plusSeconds(60)));
    }

    @Test
    void groupedUnderACtoOfTheFaultedPonStillCounts() {
        var cto = topology.nodes(Topology.NodeType.CTO).stream()
                .filter(node -> pon.id().equals(node.parentId())).findFirst().orElseThrow();
        var ticket = new Ticket(cto.customerIds().getFirst(), start.plusSeconds(30), "BEFORE_NOTICE", cto.id());
        assertEquals(Verdict.CORRECT_GROUP, judge.judge(ticket, faults, start.plusSeconds(60)));
    }

    @Test
    void ticketGroupedWithoutAnyFaultBehindItIsWrong() {
        var ticket = new Ticket(outside, start.plusSeconds(30), "AFTER_NOTICE", otherPon.id());
        assertEquals(Verdict.WRONG_GROUP, judge.judge(ticket, faults, start.plusSeconds(60)));
    }

    @Test
    void individualTicketInsideAnActiveFaultIsAMissedGroup() {
        var ticket = new Ticket(inside, start.plusSeconds(30), "INDIVIDUAL_TICKET", null);
        assertEquals(Verdict.MISSED_GROUP, judge.judge(ticket, faults, start.plusSeconds(60)));
    }

    @Test
    void individualTicketOutsideFaultsIsCorrect() {
        var ticket = new Ticket(outside, start.plusSeconds(30), "INDIVIDUAL_TICKET", null);
        assertEquals(Verdict.CORRECT_INDIVIDUAL, judge.judge(ticket, faults, start.plusSeconds(60)));
    }

    @Test
    void contactAfterTheFaultEndedIsNotAMissedGroup() {
        var ended = List.of(new Fault(pon.id(), start, start.plusSeconds(60)));
        var ticket = new Ticket(inside, start.plusSeconds(90), "NO_ACTIVE_ISSUE", null);
        assertEquals(Verdict.CORRECT_INDIVIDUAL, judge.judge(ticket, ended, start.plusSeconds(120)));
    }

    @Test
    void ticketWaitingForCorrelationIsNotJudged() {
        var ticket = new Ticket(inside, start.plusSeconds(3), "PENDING_CORRELATION", null);
        assertEquals(Verdict.PENDING, judge.judge(ticket, faults, start.plusSeconds(4)));
    }
}
