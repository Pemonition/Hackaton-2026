package com.pemonition.hackathon.signalx.web;

import com.pemonition.hackathon.signalx.contract.Contract.FaultCause;
import com.pemonition.hackathon.signalx.incident.FieldOrderSuggester;
import com.pemonition.hackathon.signalx.incident.FieldOrderSuggester.FieldOrder;
import com.pemonition.hackathon.signalx.incident.Messages;
import com.pemonition.hackathon.signalx.incident.RestorationEstimator;
import com.pemonition.hackathon.signalx.incident.RestorationEstimator.Estimate;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

/** Operation panel: incidents, their timeline and affected customers. */
@RestController
@RequestMapping("/api/incidents")
@ConditionalOnProperty(name = "signalx.detector.enabled", havingValue = "true")
public class IncidentController {
    private static final String SUMMARY_SQL = """
            SELECT i.*,
                   (SELECT count(*) FROM incident_customers c WHERE c.incident_id = i.id AND c.restored_at IS NOT NULL) AS restored_count,
                   (SELECT count(*) FROM customer_notifications n WHERE n.incident_id = i.id) AS notifications_count,
                   (SELECT count(*) FROM customer_contacts k WHERE k.incident_id = i.id) AS contacts_count
            FROM incidents i
            """;

    private final JdbcTemplate jdbc;
    private final RestorationEstimator restoration;

    public IncidentController(JdbcTemplate jdbc, RestorationEstimator restoration) {
        this.jdbc = jdbc;
        this.restoration = restoration;
    }

    public record IncidentSummary(
            UUID id, String code, String status, String cause, String causeLabel, String rootNodeId, String rootNodeType,
            String rootNodeName, String areaNames, int affectedCount, long restoredCount, long notificationsSent,
            long contactsReceived, Instant firstEventAt, Instant openedAt, Instant resolvedAt, double detectionSeconds) {}

    public record TimelineEntry(Instant at, String type, String message) {}

    public record AffectedCustomer(String customerId, String downReason, Instant linkedAt, Instant notifiedAt, Instant restoredAt) {}

    /**
     * {@code restoration} is only present while the incident is active. {@code fieldOrder} is absent for merged
     * incidents: the incident that absorbed them carries the single order.
     */
    public record IncidentDetail(IncidentSummary incident, List<TimelineEntry> timeline, List<AffectedCustomer> customers,
                                 String customerMessage, Estimate restoration, FieldOrder fieldOrder) {}

    @GetMapping
    public List<IncidentSummary> list(@RequestParam(defaultValue = "all") String status,
                                      @RequestParam(defaultValue = "30") int limit) {
        var safeLimit = Math.clamp(limit, 1, 200);
        return switch (status.toLowerCase()) {
            case "active" -> jdbc.query(SUMMARY_SQL + " WHERE i.status = 'ACTIVE' ORDER BY i.opened_at DESC LIMIT ?", IncidentController::summary, safeLimit);
            case "resolved" -> jdbc.query(SUMMARY_SQL + " WHERE i.status IN ('RESOLVED', 'MERGED') ORDER BY i.opened_at DESC LIMIT ?", IncidentController::summary, safeLimit);
            default -> jdbc.query(SUMMARY_SQL + " ORDER BY (i.status = 'ACTIVE') DESC, i.opened_at DESC LIMIT ?", IncidentController::summary, safeLimit);
        };
    }

    @GetMapping("/{id}")
    public IncidentDetail detail(@PathVariable UUID id) {
        var incidents = jdbc.query(SUMMARY_SQL + " WHERE i.id = ?", IncidentController::summary, id);
        if (incidents.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        var incident = incidents.getFirst();
        var timeline = jdbc.query("SELECT at, type, message FROM incident_timeline WHERE incident_id = ? ORDER BY at, id",
                (rs, i) -> new TimelineEntry(instant(rs, "at"), rs.getString("type"), rs.getString("message")), id);
        var customers = jdbc.query("""
                SELECT customer_id, down_reason, linked_at, notified_at, restored_at FROM incident_customers
                WHERE incident_id = ? ORDER BY customer_id LIMIT 60""",
                (rs, i) -> new AffectedCustomer(rs.getString(1), rs.getString(2), instant(rs, "linked_at"),
                        instant(rs, "notified_at"), instant(rs, "restored_at")), id);
        var cause = FaultCause.valueOf(incident.cause());
        var active = "ACTIVE".equals(incident.status());
        var message = active
                ? Messages.start(incident.code(), incident.areaNames(), cause)
                : Messages.resolved(incident.code(), incident.areaNames());
        var estimate = active ? restoration.estimate(cause, incident.openedAt()) : null;
        var fieldOrder = "MERGED".equals(incident.status()) ? null
                : FieldOrderSuggester.suggest(cause, incident.rootNodeType(), incident.rootNodeId(),
                        incident.rootNodeName(), incident.areaNames());
        return new IncidentDetail(incident, timeline, customers, message, estimate, fieldOrder);
    }

    static IncidentSummary summary(ResultSet rs, int row) throws SQLException {
        var cause = rs.getString("probable_cause");
        var first = instant(rs, "first_event_at");
        var opened = instant(rs, "opened_at");
        return new IncidentSummary(
                rs.getObject("id", UUID.class), rs.getString("code"), rs.getString("status"), cause,
                FaultCause.valueOf(cause).label(), rs.getString("root_node_id"), rs.getString("root_node_type"),
                rs.getString("root_node_name"), rs.getString("area_names"), rs.getInt("affected_count"),
                rs.getLong("restored_count"), rs.getLong("notifications_count"), rs.getLong("contacts_count"),
                first, opened, instant(rs, "resolved_at"),
                (opened.toEpochMilli() - first.toEpochMilli()) / 1000.0);
    }

    static Instant instant(ResultSet rs, String column) throws SQLException {
        var value = rs.getTimestamp(column);
        return value == null ? null : value.toInstant();
    }
}
