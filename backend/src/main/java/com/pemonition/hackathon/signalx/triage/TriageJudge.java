package com.pemonition.hackathon.signalx.triage;

import com.pemonition.hackathon.signalx.topology.Topology;

import java.time.Instant;
import java.util.List;

/**
 * Checks the triage after the fact: was each support ticket put in the right root-cause group?
 * It compares the detector's decision with the simulator's ground truth (the injected faults). Only the
 * triage board uses it to show quality; the detector never reads the ground truth.
 */
public final class TriageJudge {
    /** Same rule as the Demo Day metrics: an incident matches a fault when they share half the smaller customer set. */
    static final double MATCH_OVERLAP = 0.5;
    /** A grouped ticket may arrive shortly after the fault ended, while the incident waits for customers to return. */
    static final long GROUPED_GRACE_SECONDS = 60;
    static final long EARLY_SECONDS = 5;

    public enum Verdict {
        /** Grouped under the incident of the fault that really affected the customer. */
        CORRECT_GROUP,
        /** Grouped, but no injected fault explains this customer's outage. */
        WRONG_GROUP,
        /** Handled alone although the customer was inside a massive fault. */
        MISSED_GROUP,
        /** Handled alone and no massive fault covered the customer. */
        CORRECT_INDIVIDUAL,
        /** Still waiting for correlation: not judged yet. */
        PENDING
    }

    public record Fault(String nodeId, Instant startedAt, Instant endedAt) {}

    /** {@code groupRootNodeId} is the root of the incident the ticket is grouped under, or null. */
    public record Ticket(String customerId, Instant occurredAt, String outcome, String groupRootNodeId) {}

    private final Topology topology;

    public TriageJudge(Topology topology) {
        this.topology = topology;
    }

    public Verdict judge(Ticket ticket, List<Fault> faults, Instant now) {
        if ("PENDING_CORRELATION".equals(ticket.outcome())) return Verdict.PENDING;
        if (ticket.groupRootNodeId() != null) {
            for (var fault : faults) {
                if (covers(fault, ticket, now, GROUPED_GRACE_SECONDS)
                        && topology.overlap(fault.nodeId(), ticket.groupRootNodeId()) >= MATCH_OVERLAP) {
                    return Verdict.CORRECT_GROUP;
                }
            }
            return Verdict.WRONG_GROUP;
        }
        for (var fault : faults) {
            if (covers(fault, ticket, now, 0)) return Verdict.MISSED_GROUP;
        }
        return Verdict.CORRECT_INDIVIDUAL;
    }

    private boolean covers(Fault fault, Ticket ticket, Instant now, long graceSeconds) {
        if (!topology.contains(fault.nodeId(), ticket.customerId())) return false;
        var end = fault.endedAt() == null ? now : fault.endedAt();
        return !ticket.occurredAt().isBefore(fault.startedAt().minusSeconds(EARLY_SECONDS))
                && !ticket.occurredAt().isAfter(end.plusSeconds(graceSeconds));
    }
}
