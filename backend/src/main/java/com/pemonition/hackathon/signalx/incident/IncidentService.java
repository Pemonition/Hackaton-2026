package com.pemonition.hackathon.signalx.incident;

import com.pemonition.hackathon.signalx.contract.Contract.DownReason;
import com.pemonition.hackathon.signalx.contract.Contract.FaultCause;
import com.pemonition.hackathon.signalx.contract.Contract.NetworkEvent;
import com.pemonition.hackathon.signalx.topology.Topology;
import com.pemonition.hackathon.signalx.topology.Topology.Node;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collection;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

/**
 * Incident lifecycle: open one incident per failure, aggregate customers without duplicates, keep the
 * timeline, send simulated notices and close the incident when service returns.
 * Called only by {@link com.pemonition.hackathon.signalx.detection.FaultDetector} while it holds its lock;
 * database writes for new customers, restorations and contacts are batched in {@link #flush}.
 */
@Service
@ConditionalOnProperty(name = "signalx.detector.enabled", havingValue = "true")
public class IncidentService {
    private static final Logger log = LoggerFactory.getLogger(IncidentService.class);
    public static final String CHANNEL = "SMS (simulado)";

    public static final class ActiveIncident {
        private final UUID id;
        private final String code;
        private final Node root;
        private final FaultCause cause;
        private final Set<String> members = new LinkedHashSet<>();
        private final Map<String, Instant> notified = new HashMap<>();
        private final Set<String> restored = new HashSet<>();
        private String areaNames;

        ActiveIncident(UUID id, String code, Node root, FaultCause cause) {
            this.id = id;
            this.code = code;
            this.root = root;
            this.cause = cause;
        }

        public UUID id() { return id; }
        public String code() { return code; }
        public Node root() { return root; }
        public FaultCause cause() { return cause; }
        public Set<String> members() { return members; }
        public String areaNames() { return areaNames; }
    }

    private final JdbcTemplate jdbc;
    private final Topology topology;
    private final Map<UUID, ActiveIncident> active = new LinkedHashMap<>();
    private final Map<UUID, Map<String, DownReason>> pendingAttach = new HashMap<>();
    private final Map<UUID, Set<String>> pendingRestore = new HashMap<>();
    private final Map<UUID, Set<String>> pendingUnrestore = new HashMap<>();
    private final Map<UUID, int[]> pendingContacts = new HashMap<>();

    public IncidentService(JdbcTemplate jdbc, Topology topology) {
        this.jdbc = jdbc;
        this.topology = topology;
    }

    /** The in-memory network state is lost on restart, so incidents left open are closed explicitly. */
    public void closeIncidentsLeftOpen() {
        var ids = jdbc.queryForList("SELECT id FROM incidents WHERE status = 'ACTIVE'", UUID.class);
        var now = Instant.now();
        for (var id : ids) {
            jdbc.update("UPDATE incidents SET status = 'RESOLVED', resolved_at = ? WHERE id = ?", ts(now), id);
            timeline(id, now, "CLOSED_ON_RESTART", "Encerrado automaticamente: o detector foi reiniciado e perdeu o estado da rede.");
        }
        if (!ids.isEmpty()) log.info("Closed {} incidents left open by a previous run", ids.size());
    }

    public Collection<ActiveIncident> active() {
        return active.values();
    }

    /** Active incident whose failure location contains the customer and whose cause fits the down reason. */
    public ActiveIncident coveringIncident(String customerId, DownReason reason) {
        for (var incident : active.values()) {
            if (incident.members.contains(customerId)) return incident;
        }
        for (var incident : active.values()) {
            if (topology.contains(incident.root.id(), customerId) && compatible(incident.cause, reason)) return incident;
        }
        return null;
    }

    private static boolean compatible(FaultCause cause, DownReason reason) {
        return switch (cause) {
            case POWER_OUTAGE -> reason == DownReason.DYING_GASP;
            case FIBER_CUT -> reason == DownReason.LOS;
            default -> true;
        };
    }

    public ActiveIncident open(Node root, FaultCause cause, Map<String, DownReason> customers,
                               List<ActiveIncident> children, Instant firstEventAt, Instant now) {
        var id = UUID.randomUUID();
        var code = "INC-%04d".formatted(jdbc.queryForObject("SELECT nextval('incident_code_seq')", Long.class));
        var incident = new ActiveIncident(id, code, root, cause);
        incident.members.addAll(customers.keySet());
        children.forEach(child -> incident.members.addAll(child.members));
        incident.areaNames = describeAreas(incident.members);

        jdbc.update("""
                INSERT INTO incidents (id, code, status, probable_cause, root_node_id, root_node_type, root_node_name,
                                       area_names, affected_count, first_event_at, opened_at)
                VALUES (?, ?, 'ACTIVE', ?, ?, ?, ?, ?, ?, ?, ?)""",
                id, code, cause.name(), root.id(), root.type().name(), root.name(), incident.areaNames,
                incident.members.size(), ts(firstEventAt), ts(now));
        insertCustomers(id, customers, now);
        notifyCustomers(incident, customers.keySet(), "START", now);
        customers.keySet().forEach(customerId -> incident.notified.put(customerId, now));

        timeline(id, firstEventAt, "FIRST_SIGNAL", "Primeiro sinal de queda registrado na rede.");
        timeline(id, now, "DETECTED", "Falha massiva detectada: %s em %s (%s). %d clientes afetados."
                .formatted(cause.label().toLowerCase(), root.name(), incident.areaNames, customers.size()));
        timeline(id, now, "NOTIFIED_START", "Aviso de início enviado para %d clientes (%s).".formatted(customers.size(), CHANNEL));
        timeline(id, now, "FIELD_ORDER", FieldOrderSuggester.suggest(cause, root.type().name(), root.id(), root.name(),
                incident.areaNames).timelineMessage());

        for (var child : children) {
            jdbc.update("""
                    INSERT INTO incident_customers (incident_id, customer_id, down_reason, linked_at, notified_at, restored_at)
                    SELECT ?, customer_id, down_reason, linked_at, notified_at, restored_at
                    FROM incident_customers WHERE incident_id = ? ON CONFLICT DO NOTHING""", id, child.id);
            jdbc.update("UPDATE incidents SET status = 'MERGED', merged_into = ?, resolved_at = ? WHERE id = ?", id, ts(now), child.id);
            timeline(child.id, now, "MERGED", "Agrupado ao incidente %s em %s.".formatted(code, root.name()));
            timeline(id, now, "MERGED", "Absorveu %s (%d clientes já avisados).".formatted(child.code, child.members.size()));
            incident.notified.putAll(child.notified);
            incident.restored.addAll(child.restored);
            active.remove(child.id);
        }
        linkPendingContacts(id, customers.keySet());
        active.put(id, incident);
        log.info("Opened {}: {} at {} with {} customers", code, cause, root.id(), incident.members.size());
        return incident;
    }

    public void attach(ActiveIncident incident, String customerId, DownReason reason) {
        if (incident.members.add(customerId)) {
            pendingAttach.computeIfAbsent(incident.id, key -> new LinkedHashMap<>()).put(customerId, reason);
        } else if (incident.restored.remove(customerId)) {
            var restoring = pendingRestore.get(incident.id);
            if (restoring != null) restoring.remove(customerId);
            pendingUnrestore.computeIfAbsent(incident.id, key -> new HashSet<>()).add(customerId);
        }
    }

    public void restored(UUID incidentId, String customerId) {
        var incident = active.get(incidentId);
        if (incident == null || !incident.members.contains(customerId)) return;
        if (incident.restored.add(customerId)) {
            pendingRestore.computeIfAbsent(incidentId, key -> new HashSet<>()).add(customerId);
        }
    }

    /** Records a support contact once (idempotent by event id) and classifies it. */
    public void recordContact(NetworkEvent event, ActiveIncident incident, boolean customerDown, boolean isolated, Instant now) {
        String outcome;
        UUID incidentId = null;
        if (incident != null) {
            incidentId = incident.id;
            var notifiedAt = incident.notified.get(event.customerId());
            var after = notifiedAt != null && !event.occurredAt().isBefore(notifiedAt);
            outcome = after ? "AFTER_NOTICE" : "BEFORE_NOTICE";
            pendingContacts.computeIfAbsent(incident.id, key -> new int[2])[after ? 0 : 1]++;
        } else if (customerDown && isolated) {
            outcome = "INDIVIDUAL_TICKET";
        } else if (customerDown) {
            outcome = "PENDING_CORRELATION";
        } else {
            outcome = "NO_ACTIVE_ISSUE";
        }
        jdbc.update("""
                INSERT INTO customer_contacts (event_id, customer_id, occurred_at, received_at, incident_id, outcome)
                VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT (event_id) DO NOTHING""",
                event.eventId(), event.customerId(), ts(event.occurredAt()), ts(now), incidentId, outcome);
    }

    /** An outage that stayed isolated: contacts waiting for correlation become an individual ticket. */
    public void markIndividual(String customerId) {
        jdbc.update("UPDATE customer_contacts SET outcome = 'INDIVIDUAL_TICKET' WHERE customer_id = ? AND outcome = 'PENDING_CORRELATION'", customerId);
    }

    /** Writes batched changes, then resolves incidents whose customers are back online. */
    public void flush(Instant now, Set<String> activeAlarms, double resolveRatio) {
        for (var entry : pendingAttach.entrySet()) {
            var incident = active.get(entry.getKey());
            if (incident == null || entry.getValue().isEmpty()) continue;
            insertCustomers(incident.id, entry.getValue(), now);
            notifyCustomers(incident, entry.getValue().keySet(), "START", now);
            entry.getValue().keySet().forEach(customerId -> incident.notified.put(customerId, now));
            incident.areaNames = describeAreas(incident.members);
            jdbc.update("UPDATE incidents SET affected_count = ?, area_names = ? WHERE id = ?", incident.members.size(), incident.areaNames, incident.id);
            timeline(incident.id, now, "CUSTOMERS_ADDED", "+%d clientes vinculados ao incidente e avisados (total %d). Nenhum chamado duplicado."
                    .formatted(entry.getValue().size(), incident.members.size()));
            linkPendingContacts(incident.id, entry.getValue().keySet());
        }
        pendingRestore.forEach((incidentId, customers) -> updateRestored(incidentId, customers, now));
        pendingUnrestore.forEach((incidentId, customers) -> updateRestored(incidentId, customers, null));
        pendingContacts.forEach((incidentId, counts) -> {
            if (active.containsKey(incidentId)) {
                timeline(incidentId, now, "CONTACTS", "%d contato(s) de clientes já vinculados (%d após o aviso). Respondidos com a mensagem do incidente."
                        .formatted(counts[0] + counts[1], counts[0]));
            }
        });
        pendingAttach.clear();
        pendingRestore.clear();
        pendingUnrestore.clear();
        pendingContacts.clear();

        for (var incident : List.copyOf(active.values())) {
            var needed = Math.ceil(resolveRatio * incident.members.size());
            if (incident.restored.size() >= needed && !activeAlarms.contains(incident.root.id())) {
                resolve(incident, now);
            }
        }
    }

    private void resolve(ActiveIncident incident, Instant now) {
        jdbc.update("UPDATE incidents SET status = 'RESOLVED', resolved_at = ? WHERE id = ?", ts(now), incident.id);
        timeline(incident.id, now, "RESTORED", "Serviço normalizado: %d de %d clientes reconectados."
                .formatted(incident.restored.size(), incident.members.size()));
        var tickets = jdbc.queryForObject("""
                SELECT count(*) FROM customer_contacts
                WHERE incident_id = ? OR incident_id IN (SELECT id FROM incidents WHERE merged_into = ?)""",
                Long.class, incident.id, incident.id);
        if (tickets != null && tickets > 0) {
            timeline(incident.id, now, "TICKETS_CLOSED", "%d chamado(s) do grupo encerrados juntos com a causa raiz."
                    .formatted(tickets));
        }
        notifyCustomers(incident, incident.members, "RESOLVED", now);
        timeline(incident.id, now, "NOTIFIED_RESOLVED", "Aviso de normalização enviado para %d clientes (%s)."
                .formatted(incident.members.size(), CHANNEL));
        active.remove(incident.id);
        log.info("Resolved {}", incident.code);
    }

    private void insertCustomers(UUID incidentId, Map<String, DownReason> customers, Instant now) {
        var rows = new ArrayList<Object[]>();
        customers.forEach((customerId, reason) -> rows.add(new Object[]{incidentId, customerId, reason.name(), ts(now), ts(now)}));
        jdbc.batchUpdate("""
                INSERT INTO incident_customers (incident_id, customer_id, down_reason, linked_at, notified_at)
                VALUES (?, ?, ?, ?, ?) ON CONFLICT DO NOTHING""", rows);
    }

    private void updateRestored(UUID incidentId, Set<String> customers, Instant at) {
        var rows = customers.stream().map(customerId -> new Object[]{at == null ? null : ts(at), incidentId, customerId}).toList();
        jdbc.batchUpdate("UPDATE incident_customers SET restored_at = ? WHERE incident_id = ? AND customer_id = ?", rows);
    }

    private void notifyCustomers(ActiveIncident incident, Collection<String> customers, String kind, Instant now) {
        var message = "START".equals(kind)
                ? Messages.start(incident.code, incident.areaNames, incident.cause)
                : Messages.resolved(incident.code, incident.areaNames);
        var rows = customers.stream().map(customerId -> new Object[]{incident.id, customerId, kind, CHANNEL, message, ts(now)}).toList();
        jdbc.batchUpdate("""
                INSERT INTO customer_notifications (incident_id, customer_id, kind, channel, message, sent_at)
                VALUES (?, ?, ?, ?, ?, ?)""", rows);
    }

    private void linkPendingContacts(UUID incidentId, Collection<String> customers) {
        if (customers.isEmpty()) return;
        jdbc.update("""
                UPDATE customer_contacts SET incident_id = ?, outcome = 'BEFORE_NOTICE'
                WHERE outcome = 'PENDING_CORRELATION' AND customer_id = ANY (?)""",
                incidentId, customers.toArray(String[]::new));
    }

    private void timeline(UUID incidentId, Instant at, String type, String message) {
        jdbc.update("INSERT INTO incident_timeline (incident_id, at, type, message) VALUES (?, ?, ?, ?)", incidentId, ts(at), type, message);
    }

    private String describeAreas(Collection<String> customers) {
        var areas = new LinkedHashSet<String>();
        for (var customerId : customers) {
            var customer = topology.customer(customerId);
            if (customer != null) areas.add(topology.areaName(customer.areaId()));
        }
        var names = new ArrayList<>(areas);
        var text = String.join(", ", names.subList(0, Math.min(4, names.size())));
        return names.size() > 4 ? text + " e mais " + (names.size() - 4) : text;
    }

    private static Timestamp ts(Instant instant) {
        return Timestamp.from(instant);
    }
}
