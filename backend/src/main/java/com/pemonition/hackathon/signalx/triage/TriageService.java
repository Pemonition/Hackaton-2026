package com.pemonition.hackathon.signalx.triage;

import com.pemonition.hackathon.signalx.contract.Contract.ControlCommand;
import com.pemonition.hackathon.signalx.contract.Contract.FaultCause;
import com.pemonition.hackathon.signalx.detection.FaultDetector;
import com.pemonition.hackathon.signalx.queue.EventBus;
import com.pemonition.hackathon.signalx.queue.EventBus.Channel;
import com.pemonition.hackathon.signalx.topology.Topology;
import com.pemonition.hackathon.signalx.triage.TriageJudge.Verdict;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * Triage board: support tickets (customer contacts) grouped by root cause. A root-cause group is a
 * non-merged incident; tickets of incidents merged into it belong to the same group. A ticket's status
 * follows its group, so solving the root cause closes every ticket of the group at once.
 * No schema change: the status is derived from {@code customer_contacts} and {@code incidents}.
 * <p>
 * Follow-up agent (rules, no AI): every ticket of a group gets the incident message as soon as it is linked,
 * and when the group closes the agent checks each ticket's customer against the live network state. A
 * customer still offline keeps the ticket open as a post-restoration follow-up instead of closing it falsely.
 */
@Service
@ConditionalOnProperty(name = "signalx.detector.enabled", havingValue = "true")
public class TriageService {
    static final int MAX_GROUPS = 12;
    static final int MAX_SAMPLE = 120;
    static final int MAX_TICKETS = 5000;
    static final Duration RECENT = Duration.ofMinutes(30);

    /** {@code firstResponseSeconds}: contact until the first answer; {@code closeSeconds}: contact until closed. */
    public record TicketView(String eventId, String customerId, Instant occurredAt, String status, String verdict,
                             Double firstResponseSeconds, Double closeSeconds) {}

    public record Group(
            UUID incidentId, String code, String status, String cause, String causeLabel, String rootNodeId,
            String rootNodeType, String rootNodeName, String areaNames, int affectedCustomers, int tickets,
            int openTickets, int closedTickets, int followUps, int confirmed, int questioned, Instant openedAt, Instant resolvedAt,
            List<TicketView> sample) {}

    public record Queue(int tickets, List<TicketView> sample) {}

    public record Quality(int evaluated, int correct, int wrongGroup, int missedGroup, Double accuracy) {}

    public record Board(
            int ticketsReceived, int groupedTickets, int rootCauseGroups, int activeGroups, int workItems,
            int closedByGroup, int closedAtFirstContact, int largestGroupClosed, Double avgFirstResponseSeconds,
            Double avgCloseSeconds, Quality quality, List<Group> groups, Queue individual, Queue inTriage,
            Queue followUp, Instant generatedAt) {}

    public record ResolveResult(String code, int faultsEnded, int ticketsToClose, String message) {}

    private record Incident(UUID id, String code, String status, UUID mergedInto, String cause, String rootNodeId,
                            String rootNodeType, String rootNodeName, String areaNames, int affected,
                            Instant openedAt, Instant resolvedAt) {}

    private record Contact(String eventId, String customerId, Instant occurredAt, Instant receivedAt, String outcome,
                           UUID incidentId) {}

    private final JdbcTemplate jdbc;
    private final Topology topology;
    private final EventBus bus;
    private final FaultDetector detector;
    private final TriageJudge judge;

    public TriageService(JdbcTemplate jdbc, Topology topology, EventBus bus, FaultDetector detector) {
        this.jdbc = jdbc;
        this.topology = topology;
        this.bus = bus;
        this.detector = detector;
        this.judge = new TriageJudge(topology);
    }

    public Board board() {
        var now = Instant.now();
        var incidents = new HashMap<UUID, Incident>();
        jdbc.query("""
                SELECT id, code, status, merged_into, probable_cause, root_node_id, root_node_type, root_node_name,
                       area_names, affected_count, opened_at, resolved_at FROM incidents""", rs -> {
            var incident = new Incident(rs.getObject("id", UUID.class), rs.getString("code"), rs.getString("status"),
                    rs.getObject("merged_into", UUID.class), rs.getString("probable_cause"), rs.getString("root_node_id"),
                    rs.getString("root_node_type"), rs.getString("root_node_name"), rs.getString("area_names"),
                    rs.getInt("affected_count"), instant(rs.getTimestamp("opened_at")), instant(rs.getTimestamp("resolved_at")));
            incidents.put(incident.id(), incident);
        });
        var contacts = jdbc.query("""
                SELECT event_id, customer_id, occurred_at, received_at, outcome, incident_id FROM customer_contacts
                ORDER BY occurred_at DESC LIMIT ?""",
                (rs, i) -> new Contact(rs.getString(1), rs.getString(2), instant(rs.getTimestamp(3)),
                        instant(rs.getTimestamp(4)), rs.getString(5), rs.getObject(6, UUID.class)), MAX_TICKETS);
        var faults = jdbc.query("""
                SELECT node_id, started_at, ended_at FROM scenario_faults WHERE affected_customers > 0""",
                (rs, i) -> new TriageJudge.Fault(rs.getString(1), instant(rs.getTimestamp(2)), instant(rs.getTimestamp(3))));

        var byGroup = new LinkedHashMap<UUID, List<TicketView>>();
        var individual = new ArrayList<TicketView>();
        var inTriage = new ArrayList<TicketView>();
        var followUp = new ArrayList<TicketView>();
        var responseTimes = new ArrayList<Double>();
        var closeTimes = new ArrayList<Double>();
        var closedPerGroup = new HashMap<UUID, Integer>();
        int closedByGroup = 0, firstContact = 0, evaluated = 0, correct = 0, wrong = 0, missed = 0;
        for (var contact : contacts) {
            var group = contact.incidentId() == null ? null : root(incidents, contact.incidentId());
            var verdict = judge.judge(new TriageJudge.Ticket(contact.customerId(), contact.occurredAt(), contact.outcome(),
                    group == null ? null : group.rootNodeId()), faults, now);
            switch (verdict) {
                case CORRECT_GROUP, CORRECT_INDIVIDUAL -> { evaluated++; correct++; }
                case WRONG_GROUP -> { evaluated++; wrong++; }
                case MISSED_GROUP -> { evaluated++; missed++; }
                case PENDING -> { }
            }
            String status;
            Double response = null;
            Double close = null;
            if (group != null) {
                // The incident message answers the ticket as soon as it is linked: on arrival, or when the group opens.
                var answeredAt = later(contact.receivedAt(), group.openedAt());
                response = seconds(contact.occurredAt(), answeredAt);
                if ("ACTIVE".equals(group.status())) {
                    status = "OPEN_IN_GROUP";
                } else if (stillDownSince(contact.customerId(), group.resolvedAt())) {
                    status = "FOLLOW_UP";
                } else {
                    status = "CLOSED_WITH_GROUP";
                    closedByGroup++;
                    closedPerGroup.merge(group.id(), 1, Integer::sum);
                    close = group.resolvedAt() == null ? null : seconds(contact.occurredAt(), later(answeredAt, group.resolvedAt()));
                }
            } else {
                // An isolated outage or a contact still in triage ends when the customer is back online.
                var down = detector.customerState(contact.customerId()).offline();
                status = switch (contact.outcome()) {
                    case "INDIVIDUAL_TICKET" -> down ? "OPEN_INDIVIDUAL" : "CLOSED_INDIVIDUAL";
                    case "PENDING_CORRELATION" -> down ? "IN_TRIAGE" : "CLOSED_FIRST_CONTACT";
                    default -> "CLOSED_FIRST_CONTACT";
                };
                if ("CLOSED_FIRST_CONTACT".equals(status)) firstContact++;
            }
            if (response != null) responseTimes.add(response);
            if (close != null) closeTimes.add(close);
            var view = new TicketView(contact.eventId(), contact.customerId(), contact.occurredAt(), status, verdict.name(),
                    response, close);
            if (group != null) byGroup.computeIfAbsent(group.id(), key -> new ArrayList<>()).add(view);
            if ("FOLLOW_UP".equals(status)) followUp.add(view);
            else if ("OPEN_INDIVIDUAL".equals(status)) individual.add(view);
            else if ("IN_TRIAGE".equals(status)) inTriage.add(view);
        }

        // Groups on screen: every active root cause, then the most recent resolved ones that had tickets.
        var shown = new ArrayList<Group>();
        incidents.values().stream()
                .filter(incident -> !"MERGED".equals(incident.status()))
                .filter(incident -> "ACTIVE".equals(incident.status())
                        || (byGroup.containsKey(incident.id()) && incident.resolvedAt() != null
                        && incident.resolvedAt().isAfter(now.minus(RECENT))))
                .sorted(Comparator.comparing((Incident incident) -> !"ACTIVE".equals(incident.status()))
                        .thenComparing(Incident::openedAt, Comparator.reverseOrder()))
                .limit(MAX_GROUPS)
                .forEach(incident -> shown.add(group(incident, byGroup.getOrDefault(incident.id(), List.of()))));

        var activeGroups = (int) incidents.values().stream().filter(incident -> "ACTIVE".equals(incident.status())).count();
        var grouped = byGroup.values().stream().mapToInt(List::size).sum();
        var quality = new Quality(evaluated, correct, wrong, missed, evaluated == 0 ? null : (double) correct / evaluated);
        var largest = closedPerGroup.values().stream().mapToInt(Integer::intValue).max().orElse(0);
        return new Board(contacts.size(), grouped, byGroup.size(), activeGroups,
                byGroup.size() + individual.size() + inTriage.size() + followUp.size(), closedByGroup, firstContact,
                largest, average(responseTimes), average(closeTimes), quality, shown,
                new Queue(individual.size(), sample(individual)), new Queue(inTriage.size(), sample(inTriage)),
                new Queue(followUp.size(), sample(followUp)), now);
    }

    /**
     * The team solved the root cause. In this simulated network the field repair is the simulator ending the
     * fault: service returns, the detector resolves the incident and every ticket of the group closes with it.
     */
    public ResolveResult resolve(UUID incidentId) {
        var rows = jdbc.query("SELECT code, status, root_node_id FROM incidents WHERE id = ?",
                (rs, i) -> new String[]{rs.getString(1), rs.getString(2), rs.getString(3)}, incidentId);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Grupo não encontrado.");
        var code = rows.getFirst()[0];
        var root = rows.getFirst()[2];
        if (!"ACTIVE".equals(rows.getFirst()[1])) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "O grupo %s já está encerrado.".formatted(code));
        }
        var faultIds = jdbc.query("SELECT fault_id, node_id FROM scenario_faults WHERE ended_at IS NULL AND affected_customers > 0",
                        (rs, i) -> new String[]{rs.getString(1), rs.getString(2)}).stream()
                .filter(fault -> topology.overlap(fault[1], root) >= TriageJudge.MATCH_OVERLAP)
                .map(fault -> fault[0])
                .toList();
        if (faultIds.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.CONFLICT,
                    "Nenhuma falha ativa encontrada para %s: o serviço já está voltando e o grupo será encerrado sozinho.".formatted(code));
        }
        faultIds.forEach(faultId -> bus.publish(Channel.CONTROL, new ControlCommand(ControlCommand.END_FAULT, null, null, faultId, null)));
        var tickets = countTickets(incidentId);
        var message = "Causa raiz tratada pela equipe de campo (simulado). Ao normalizar, %d chamado(s) do grupo serão encerrados juntos."
                .formatted(tickets);
        jdbc.update("INSERT INTO incident_timeline (incident_id, at, type, message) VALUES (?, ?, 'ROOT_CAUSE_FIXED', ?)",
                incidentId, Timestamp.from(Instant.now()), message);
        return new ResolveResult(code, faultIds.size(), tickets, message);
    }

    int countTickets(UUID incidentId) {
        var value = jdbc.queryForObject("""
                SELECT count(*) FROM customer_contacts
                WHERE incident_id = ? OR incident_id IN (SELECT id FROM incidents WHERE merged_into = ?)""",
                Long.class, incidentId, incidentId);
        return value == null ? 0 : value.intValue();
    }

    private Group group(Incident incident, List<TicketView> tickets) {
        int open = 0, closed = 0, followUps = 0, confirmed = 0, questioned = 0;
        for (var ticket : tickets) {
            switch (ticket.status()) {
                case "OPEN_IN_GROUP" -> open++;
                case "FOLLOW_UP" -> followUps++;
                default -> closed++;
            }
            if (Verdict.CORRECT_GROUP.name().equals(ticket.verdict())) confirmed++;
            else if (Verdict.WRONG_GROUP.name().equals(ticket.verdict())) questioned++;
        }
        return new Group(incident.id(), incident.code(), incident.status(), incident.cause(),
                FaultCause.valueOf(incident.cause()).label(), incident.rootNodeId(), incident.rootNodeType(),
                incident.rootNodeName(), incident.areaNames(), incident.affected(), tickets.size(), open, closed, followUps,
                confirmed, questioned, incident.openedAt(), incident.resolvedAt(), sample(tickets));
    }

    /** Follows merges up to the root-cause incident that absorbed this one. */
    private static Incident root(Map<UUID, Incident> incidents, UUID id) {
        var current = incidents.get(id);
        for (var hops = 0; current != null && current.mergedInto() != null && hops < 10; hops++) {
            var parent = incidents.get(current.mergedInto());
            if (parent == null) break;
            current = parent;
        }
        return current;
    }

    private static List<TicketView> sample(List<TicketView> tickets) {
        return tickets.size() <= MAX_SAMPLE ? tickets : tickets.subList(0, MAX_SAMPLE);
    }

    /** Offline now, and already offline when the group closed (not a new, unrelated outage). */
    private boolean stillDownSince(String customerId, Instant resolvedAt) {
        var state = detector.customerState(customerId);
        return state.offline() && (resolvedAt == null || state.since() == null || !state.since().isAfter(resolvedAt));
    }

    private static Instant later(Instant a, Instant b) {
        if (a == null) return b;
        if (b == null) return a;
        return a.isAfter(b) ? a : b;
    }

    private static Double seconds(Instant from, Instant to) {
        if (from == null || to == null) return null;
        return Math.max(0, Duration.between(from, to).toMillis() / 1000.0);
    }

    private static Double average(List<Double> values) {
        return values.isEmpty() ? null : values.stream().mapToDouble(Double::doubleValue).average().orElse(0);
    }

    private static Instant instant(Timestamp timestamp) {
        return timestamp == null ? null : timestamp.toInstant();
    }
}
