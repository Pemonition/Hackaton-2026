package com.pemonition.hackathon.signalx.web;

import com.pemonition.hackathon.signalx.contract.Contract.FaultCause;
import com.pemonition.hackathon.signalx.detection.FaultDetector;
import com.pemonition.hackathon.signalx.incident.Messages;
import com.pemonition.hackathon.signalx.incident.RestorationEstimator;
import com.pemonition.hackathon.signalx.incident.RestorationEstimator.Estimate;
import com.pemonition.hackathon.signalx.topology.Topology;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

import java.time.Instant;
import java.util.List;
import java.util.Locale;
import java.util.UUID;

/** Support desk lookup: is this customer linked to an active incident, and what should the agent say? */
@RestController
@RequestMapping("/api/support")
@ConditionalOnProperty(name = "signalx.detector.enabled", havingValue = "true")
public class SupportController {
    private final JdbcTemplate jdbc;
    private final Topology topology;
    private final FaultDetector detector;
    private final RestorationEstimator restoration;

    public SupportController(JdbcTemplate jdbc, Topology topology, FaultDetector detector,
                             RestorationEstimator restoration) {
        this.jdbc = jdbc;
        this.topology = topology;
        this.detector = detector;
        this.restoration = restoration;
    }

    public record ActiveIncidentRef(UUID id, String code, String causeLabel, String areaNames, Instant openedAt) {}

    public record Notice(String kind, String channel, String message, Instant sentAt) {}

    public record CustomerLookup(
            String customerId, String name, String phone, String area, String cto, String pon, String olt,
            boolean offline, String offlineReason, Instant offlineSince, String situation,
            ActiveIncidentRef activeIncident, String messageToRelay, List<Notice> recentNotices,
            Estimate restoration) {}

    @GetMapping("/customers/{customerId}")
    public CustomerLookup lookup(@PathVariable String customerId) {
        var id = normalize(customerId);
        var customer = topology.customer(id);
        if (customer == null) throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Cliente não encontrado.");
        var state = detector.customerState(id);
        var incidents = jdbc.query("""
                SELECT i.id, i.code, i.probable_cause, i.area_names, i.opened_at FROM incidents i
                JOIN incident_customers c ON c.incident_id = i.id
                WHERE c.customer_id = ? AND i.status = 'ACTIVE' ORDER BY i.opened_at DESC LIMIT 1""",
                (rs, i) -> new ActiveIncidentRef(rs.getObject(1, UUID.class), rs.getString(2),
                        rs.getString(3), rs.getString(4), rs.getTimestamp(5).toInstant()), id);
        var notices = jdbc.query("""
                SELECT kind, channel, message, sent_at FROM customer_notifications
                WHERE customer_id = ? ORDER BY sent_at DESC LIMIT 4""",
                (rs, i) -> new Notice(rs.getString(1), rs.getString(2), rs.getString(3), rs.getTimestamp(4).toInstant()), id);

        ActiveIncidentRef active = null;
        Estimate estimate = null;
        String situation;
        String message;
        if (!incidents.isEmpty()) {
            var raw = incidents.getFirst();
            var cause = FaultCause.valueOf(raw.causeLabel());
            active = new ActiveIncidentRef(raw.id(), raw.code(), cause.label(), raw.areaNames(), raw.openedAt());
            situation = "MASSIVE_INCIDENT";
            estimate = restoration.estimate(cause, raw.openedAt());
            message = Messages.start(raw.code(), raw.areaNames(), cause) + " " + estimate.label();
        } else if (state.offline()) {
            situation = state.isolated() ? "ISOLATED_OUTAGE" : "UNDER_ANALYSIS";
            message = state.isolated()
                    ? "Não há falha massiva na região. O equipamento do cliente está sem sinal: seguir o diagnóstico individual e, se necessário, abrir chamado técnico."
                    : "O equipamento do cliente caiu há poucos segundos e a rede está sendo analisada. Informe que a verificação está em andamento e consulte novamente em instantes.";
        } else {
            situation = "ONLINE";
            message = "Nenhuma falha detectada para este cliente: a conexão está operando normalmente. Seguir o atendimento padrão.";
        }
        return new CustomerLookup(customer.id(), customer.name(), customer.phone(), topology.areaName(customer.areaId()),
                customer.ctoId(), customer.ponId(), customer.oltId(), state.offline(), state.reason(), state.since(),
                situation, active, message, notices, estimate);
    }

    private static String normalize(String value) {
        var trimmed = value.trim().toUpperCase(Locale.ROOT);
        if (trimmed.matches("\\d{1,5}")) return "CLI-%05d".formatted(Integer.parseInt(trimmed));
        return trimmed;
    }
}
