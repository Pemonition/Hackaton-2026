package com.pemonition.hackathon.signalx.web;

import com.pemonition.hackathon.signalx.contract.Contract;
import com.pemonition.hackathon.signalx.contract.Contract.EventType;
import com.pemonition.hackathon.signalx.contract.Contract.FaultCause;
import com.pemonition.hackathon.signalx.contract.Contract.NetworkEvent;
import com.pemonition.hackathon.signalx.detection.FaultDetector;
import com.pemonition.hackathon.signalx.incident.Messages;
import com.pemonition.hackathon.signalx.incident.RestorationEstimator;
import com.pemonition.hackathon.signalx.queue.EventBus;
import com.pemonition.hackathon.signalx.queue.EventBus.Channel;
import com.pemonition.hackathon.signalx.topology.Topology;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;

/**
 * Simulated customer view: what one (synthetic) customer sees — connection, tickets and the messages the
 * triage/follow-up agents sent — and a button to open a ticket. The ticket is published as the same
 * CUSTOMER_CONTACT event the simulator emits, so it goes through the real detector and agents.
 */
@RestController
@RequestMapping("/api/portal")
@ConditionalOnProperty(name = "signalx.detector.enabled", havingValue = "true")
public class CustomerPortalController {
    private static final String CUSTOMER_TEXT = "Estou sem internet. Podem verificar?";

    private final JdbcTemplate jdbc;
    private final Topology topology;
    private final FaultDetector detector;
    private final EventBus bus;
    private final RestorationEstimator restoration;

    public CustomerPortalController(JdbcTemplate jdbc, Topology topology, FaultDetector detector, EventBus bus,
                                    RestorationEstimator restoration) {
        this.jdbc = jdbc;
        this.topology = topology;
        this.detector = detector;
        this.bus = bus;
        this.restoration = restoration;
    }

    public record Ticket(String eventId, Instant openedAt, String status, String statusLabel, String groupCode) {}

    /** {@code from}: CUSTOMER or AGENT; {@code channel}: app or the simulated SMS. */
    public record ChatMessage(Instant at, String from, String channel, String text) {}

    public record CustomerView(String customerId, String name, String area, boolean offline, String offlineReason,
                               Instant offlineSince, String activeGroupCode, String restorationLabel,
                               List<Ticket> tickets, List<ChatMessage> chat) {}

    public record Suggestion(String customerId, String name, String area, String hint) {}

    private record Row(String eventId, Instant occurredAt, Instant receivedAt, String outcome, String code,
                       String status, String cause, String areaNames, Instant openedAt, Instant resolvedAt) {}

    @GetMapping("/customers/{customerId}")
    public CustomerView customer(@PathVariable String customerId) {
        var id = normalize(customerId);
        var customer = topology.customer(id);
        if (customer == null) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Cliente não encontrado.");
        var state = detector.customerState(id);

        // Tickets follow merges to the root-cause incident (the group).
        var rows = jdbc.query("""
                SELECT k.event_id, k.occurred_at, k.received_at, k.outcome,
                       g.code, g.status, g.probable_cause, g.area_names, g.opened_at, g.resolved_at
                FROM customer_contacts k
                LEFT JOIN incidents i ON i.id = k.incident_id
                LEFT JOIN incidents g ON g.id = COALESCE(i.merged_into, i.id)
                WHERE k.customer_id = ? ORDER BY k.occurred_at DESC LIMIT 10""",
                (rs, n) -> new Row(rs.getString(1), instant(rs.getTimestamp(2)), instant(rs.getTimestamp(3)),
                        rs.getString(4), rs.getString(5), rs.getString(6), rs.getString(7), rs.getString(8),
                        instant(rs.getTimestamp(9)), instant(rs.getTimestamp(10))), id);

        var chat = new ArrayList<ChatMessage>();
        var tickets = new ArrayList<Ticket>();
        for (var row : rows) {
            chat.add(new ChatMessage(row.occurredAt(), "CUSTOMER", "App", CUSTOMER_TEXT));
            String status;
            String label;
            String reply;
            var answeredAt = row.receivedAt() == null ? row.occurredAt() : row.receivedAt();
            if (row.code() != null) {
                var cause = FaultCause.valueOf(row.cause());
                if (row.openedAt() != null && row.openedAt().isAfter(answeredAt)) answeredAt = row.openedAt();
                if ("ACTIVE".equals(row.status())) {
                    status = "OPEN_IN_GROUP";
                    label = "Em atendimento junto com a falha " + row.code();
                } else if (state.offline() && (row.resolvedAt() == null || state.since() == null
                        || !state.since().isAfter(row.resolvedAt()))) {
                    status = "FOLLOW_UP";
                    label = "Em acompanhamento: a rede voltou, mas sua conexão ainda não";
                } else {
                    status = "CLOSED_WITH_GROUP";
                    label = "Encerrado: serviço normalizado";
                }
                reply = "Seu chamado foi vinculado à falha %s, já identificada pela nossa equipe. %s"
                        .formatted(row.code(), Messages.start(row.code(), row.areaNames(), cause));
            } else {
                switch (row.outcome()) {
                    case "INDIVIDUAL_TICKET" -> {
                        status = state.offline() ? "OPEN_INDIVIDUAL" : "CLOSED_INDIVIDUAL";
                        label = state.offline() ? "Encaminhado para análise técnica individual"
                                : "Encerrado: conexão restabelecida";
                        reply = "Não há falha geral na sua região: o problema parece estar no seu equipamento. "
                                + "Um técnico vai analisar o seu caso individualmente.";
                    }
                    case "PENDING_CORRELATION" -> {
                        status = state.offline() ? "IN_TRIAGE" : "CLOSED_FIRST_CONTACT";
                        label = state.offline() ? "Em triagem" : "Encerrado: conexão restabelecida";
                        reply = "Recebemos seu chamado. Estamos verificando a rede da sua região e respondemos em instantes.";
                    }
                    default -> {
                        status = "CLOSED_FIRST_CONTACT";
                        label = "Encerrado no primeiro contato";
                        reply = "Verificamos a rede: sua conexão está funcionando normalmente. Se o problema continuar, reinicie o roteador.";
                    }
                }
            }
            chat.add(new ChatMessage(answeredAt, "AGENT", "App", reply));
            tickets.add(new Ticket(row.eventId(), row.occurredAt(), status, label, row.code()));
        }
        // Proactive notices (simulated SMS) sent by the incident, even before the customer called.
        jdbc.query("SELECT kind, message, sent_at FROM customer_notifications WHERE customer_id = ? ORDER BY sent_at DESC LIMIT 10",
                rs -> {
                    var proactive = "START".equals(rs.getString(1)) ? "Aviso automático: " : "";
                    chat.add(new ChatMessage(instant(rs.getTimestamp(3)), "AGENT", "SMS (simulado)",
                            proactive + rs.getString(2)));
                }, id);
        chat.sort(Comparator.comparing(ChatMessage::at));

        var active = jdbc.query("""
                SELECT i.code, i.probable_cause, i.opened_at FROM incidents i
                JOIN incident_customers c ON c.incident_id = i.id
                WHERE c.customer_id = ? AND i.status = 'ACTIVE' ORDER BY i.opened_at DESC LIMIT 1""",
                (rs, n) -> new Object[]{rs.getString(1), rs.getString(2), instant(rs.getTimestamp(3))}, id);
        String activeCode = null;
        String estimate = null;
        if (!active.isEmpty()) {
            activeCode = (String) active.getFirst()[0];
            estimate = restoration.estimate(FaultCause.valueOf((String) active.getFirst()[1]), (Instant) active.getFirst()[2]).label();
        }
        return new CustomerView(customer.id(), customer.name(), topology.areaName(customer.areaId()), state.offline(),
                state.reason(), state.since(), activeCode, estimate, tickets, chat);
    }

    /** The customer opens a ticket ("I have no internet"). */
    @PostMapping("/customers/{customerId}/contact")
    @ResponseStatus(HttpStatus.ACCEPTED)
    public Map<String, String> contact(@PathVariable String customerId) {
        var id = normalize(customerId);
        if (topology.customer(id) == null) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Cliente não encontrado.");
        // customer_contacts.event_id is VARCHAR(40): "portal-" + 32 hex chars = 39.
        var eventId = "portal-" + UUID.randomUUID().toString().replace("-", "");
        bus.publish(Channel.NETWORK, new NetworkEvent(Contract.SCHEMA_VERSION, eventId, EventType.CUSTOMER_CONTACT, id,
                null, null, Instant.now()));
        return Map.of("status", "queued", "eventId", eventId);
    }

    /** Customers worth trying in a demo: some inside active failures, some online. */
    @GetMapping("/suggestions")
    public List<Suggestion> suggestions() {
        var result = new ArrayList<Suggestion>();
        jdbc.query("""
                SELECT c.customer_id, i.code FROM incident_customers c JOIN incidents i ON i.id = c.incident_id
                WHERE i.status = 'ACTIVE' AND c.restored_at IS NULL ORDER BY i.opened_at DESC, c.customer_id LIMIT 4""",
                rs -> {
                    var customer = topology.customer(rs.getString(1));
                    if (customer != null) result.add(new Suggestion(customer.id(), customer.name(),
                            topology.areaName(customer.areaId()), "Afetado pela falha " + rs.getString(2)));
                });
        topology.customers().values().stream()
                .filter(customer -> !detector.customerState(customer.id()).offline())
                .limit(2)
                .forEach(customer -> result.add(new Suggestion(customer.id(), customer.name(),
                        topology.areaName(customer.areaId()), "Conexão normal")));
        return result;
    }

    private static String normalize(String value) {
        var trimmed = value.trim().toUpperCase(Locale.ROOT);
        if (trimmed.matches("\\d{1,5}")) return "CLI-%05d".formatted(Integer.parseInt(trimmed));
        return trimmed;
    }

    private static Instant instant(java.sql.Timestamp timestamp) {
        return timestamp == null ? null : timestamp.toInstant();
    }
}
