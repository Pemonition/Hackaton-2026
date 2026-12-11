package com.pemonition.hackathon.signalx.metrics;

import com.pemonition.hackathon.signalx.contract.Contract.FaultTruth;
import com.pemonition.hackathon.signalx.detection.FaultDetector;
import com.pemonition.hackathon.signalx.queue.EventBus;
import com.pemonition.hackathon.signalx.queue.EventBus.Channel;
import com.pemonition.hackathon.signalx.topology.Topology;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;

/**
 * Demo Day metrics. Compares detected incidents with the simulator's ground truth (TRUTH channel):
 * detection time, faults detected, false alarms, cause accuracy and the share of contacts that arrived
 * after the customer notice. The detector never reads the ground truth.
 */
@Service
@ConditionalOnProperty(name = "signalx.detector.enabled", havingValue = "true")
public class DemoMetrics {
    /** An incident matches a fault when they share at least this share of the smaller customer set. */
    private static final double MATCH_OVERLAP = 0.5;
    private static final long GRACE_SECONDS = 20;

    private final JdbcTemplate jdbc;
    private final Topology topology;
    private final EventBus bus;
    private final FaultDetector detector;

    public record Summary(
            int faultsInjected, int faultsDetected, int faultsPending, int incidentsOpened, int falseAlarms,
            Double avgDetectionSeconds, Double maxDetectionSeconds, Double causeAccuracy,
            long contactsLinked, long contactsAfterNotice, Double contactsAfterNoticeShare,
            long individualTickets, long notificationsSent, FaultDetector.Stats stream,
            long ticketsAvoided, double ticketsAvoidedShare) {}

    private record Fault(String id, String cause, String nodeId, Instant startedAt, Instant endedAt) {}

    private record Incident(String cause, String rootNodeId, Instant openedAt) {}

    public DemoMetrics(JdbcTemplate jdbc, Topology topology, EventBus bus, FaultDetector detector) {
        this.jdbc = jdbc;
        this.topology = topology;
        this.bus = bus;
        this.detector = detector;
    }

    @EventListener(ApplicationReadyEvent.class)
    public void subscribe() {
        bus.subscribe(Channel.TRUTH, FaultTruth.class, this::record);
    }

    void record(FaultTruth truth) {
        jdbc.update("""
                INSERT INTO scenario_faults (fault_id, cause, node_id, origin, started_at, ended_at, affected_customers)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT (fault_id) DO UPDATE SET ended_at = EXCLUDED.ended_at""",
                truth.faultId(), truth.cause().name(), truth.nodeId(), truth.origin(),
                Timestamp.from(truth.startedAt()), truth.endedAt() == null ? null : Timestamp.from(truth.endedAt()),
                truth.affectedCustomers());
    }

    public Summary summary() {
        var now = Instant.now();
        var faults = jdbc.query("SELECT fault_id, cause, node_id, started_at, ended_at FROM scenario_faults WHERE affected_customers > 0",
                (rs, i) -> new Fault(rs.getString(1), rs.getString(2), rs.getString(3), rs.getTimestamp(4).toInstant(),
                        rs.getTimestamp(5) == null ? null : rs.getTimestamp(5).toInstant()));
        var incidents = jdbc.query("SELECT probable_cause, root_node_id, opened_at FROM incidents WHERE status <> 'MERGED'",
                (rs, i) -> new Incident(rs.getString(1), rs.getString(2), rs.getTimestamp(3).toInstant()));

        var matchedIncidents = new HashSet<Incident>();
        var detectionSeconds = new ArrayList<Double>();
        var correctCause = 0;
        var detected = 0;
        var pending = 0;
        for (var fault : faults) {
            Incident first = null;
            for (var incident : incidents) {
                if (!matches(fault, incident, now)) continue;
                if (matchedIncidents.add(incident) && incident.cause().equals(fault.cause())) correctCause++;
                if (first == null || incident.openedAt().isBefore(first.openedAt())) first = incident;
            }
            if (first != null) {
                detected++;
                detectionSeconds.add(Math.max(0, Duration.between(fault.startedAt(), first.openedAt()).toMillis() / 1000.0));
            } else if (Duration.between(fault.startedAt(), now).toSeconds() < GRACE_SECONDS) {
                pending++;
            }
        }
        var falseAlarms = (int) incidents.stream().filter(incident -> !matchedIncidents.contains(incident)).count();
        var after = count("SELECT count(*) FROM customer_contacts WHERE outcome = 'AFTER_NOTICE'");
        var before = count("SELECT count(*) FROM customer_contacts WHERE outcome = 'BEFORE_NOTICE'");
        var individual = count("SELECT count(*) FROM customer_contacts WHERE outcome = 'INDIVIDUAL_TICKET'");
        var notifications = count("SELECT count(*) FROM customer_notifications");

        return new Summary(
                faults.size(), detected, pending, incidents.size(), falseAlarms,
                average(detectionSeconds), detectionSeconds.stream().max(Double::compare).orElse(null),
                matchedIncidents.isEmpty() ? null : (double) correctCause / matchedIncidents.size(),
                after + before, after, after + before == 0 ? null : (double) after / (after + before),
                individual, notifications, detector.stats(),
                after + before, ticketsAvoidedShare(after + before, individual));
    }

    /**
     * Share of customer contacts that did not become a ticket because they were linked to a mass incident:
     * {@code avoided / (avoided + individual)}, or 0 when there are no contacts yet.
     */
    static double ticketsAvoidedShare(long avoided, long individual) {
        var total = avoided + individual;
        return total == 0 ? 0 : (double) avoided / total;
    }

    private boolean matches(Fault fault, Incident incident, Instant now) {
        var end = fault.endedAt() == null ? now : fault.endedAt();
        var inWindow = !incident.openedAt().isBefore(fault.startedAt().minusSeconds(5))
                && !incident.openedAt().isAfter(end.plusSeconds(30));
        return inWindow && topology.overlap(fault.nodeId(), incident.rootNodeId()) >= MATCH_OVERLAP;
    }

    private long count(String sql) {
        var value = jdbc.queryForObject(sql, Long.class);
        return value == null ? 0 : value;
    }

    private static Double average(List<Double> values) {
        return values.isEmpty() ? null : values.stream().mapToDouble(Double::doubleValue).average().orElse(0);
    }
}
