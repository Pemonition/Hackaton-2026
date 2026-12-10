package com.pemonition.hackathon.signalx.detection;

import com.pemonition.hackathon.signalx.SignalxProperties;
import com.pemonition.hackathon.signalx.contract.Contract.DownReason;
import com.pemonition.hackathon.signalx.contract.Contract.EventType;
import com.pemonition.hackathon.signalx.contract.Contract.FaultCause;
import com.pemonition.hackathon.signalx.contract.Contract.NetworkEvent;
import com.pemonition.hackathon.signalx.incident.IncidentService;
import com.pemonition.hackathon.signalx.incident.IncidentService.ActiveIncident;
import com.pemonition.hackathon.signalx.queue.EventBus;
import com.pemonition.hackathon.signalx.queue.EventBus.Channel;
import com.pemonition.hackathon.signalx.topology.Topology;
import com.pemonition.hackathon.signalx.topology.Topology.Node;
import com.pemonition.hackathon.signalx.topology.Topology.NodeType;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

/**
 * Consumes network events and decides, every two seconds, which offline customers form a massive failure.
 *
 * <p>Rules (tunable in application.properties):
 * <ul>
 *   <li>A topology node is a massive-failure candidate when at least {@code minCustomers} of its customers are
 *       offline and they are at least {@code treeRatio} (OLT/PON/CTO) or {@code areaRatio} (area) of it.</li>
 *   <li>Probable cause: an active equipment alarm on the node means equipment failure; otherwise the majority
 *       ONU reason decides: dying gasp = power outage (located by area), loss of signal = fiber cut (located in
 *       the OLT/PON/CTO tree).</li>
 *   <li>The largest valid node wins; the decision waits until no new outage arrived under it for
 *       {@code settleSeconds}, so one fault opens one incident.</li>
 *   <li>Offline customers outside any candidate for {@code isolationSeconds} are isolated outages: no incident,
 *       and they are left out of later candidates (count, ratio, cause and members).</li>
 * </ul>
 */
@Component
@ConditionalOnProperty(name = "signalx.detector.enabled", havingValue = "true")
public class FaultDetector {
    private static final Logger log = LoggerFactory.getLogger(FaultDetector.class);

    private static final class Offline {
        final DownReason reason;
        final Instant since;
        UUID incidentId;
        boolean isolated;

        Offline(DownReason reason, Instant since) {
            this.reason = reason;
            this.since = since;
        }
    }

    public record CustomerState(boolean offline, String reason, Instant since, boolean isolated) {}

    public record Stats(long eventsReceived, long telemetry, long duplicatesIgnored, long isolatedOutages,
                        int offlineNow, int activeAlarms, Instant startedAt) {}

    private record Candidate(Node node, FaultCause cause, boolean settled, Instant firstAt,
                             Map<String, DownReason> unassigned, List<ActiveIncident> children, Set<String> offlineIds) {}

    private final Topology topology;
    private final IncidentService incidents;
    private final EventBus bus;
    private final SignalxProperties.Detector settings;
    private final Map<String, Offline> offline = new HashMap<>();
    private final Map<String, Instant> alarms = new HashMap<>();
    private final Set<String> seen = Collections.newSetFromMap(new LinkedHashMap<>(16, 0.75f, false) {
        @Override
        protected boolean removeEldestEntry(Map.Entry<String, Boolean> eldest) {
            return size() > 200_000;
        }
    });
    private final Instant startedAt = Instant.now();
    private long eventsReceived;
    private long telemetry;
    private long duplicates;
    private long isolatedOutages;
    private volatile boolean running;

    public FaultDetector(Topology topology, IncidentService incidents, EventBus bus, SignalxProperties properties) {
        this.topology = topology;
        this.incidents = incidents;
        this.bus = bus;
        this.settings = properties.detector();
    }

    @EventListener(ApplicationReadyEvent.class)
    public void start() {
        synchronized (this) {
            incidents.closeIncidentsLeftOpen();
        }
        bus.subscribe(Channel.NETWORK, NetworkEvent.class, this::onEvent);
        running = true;
        log.info("Fault detector listening on {}", Channel.NETWORK.queueName());
    }

    public synchronized void onEvent(NetworkEvent event) {
        eventsReceived++;
        if (event.type() == null) return;
        if (event.type() == EventType.TELEMETRY) {
            telemetry++;
            return;
        }
        if (event.eventId() == null || !seen.add(event.eventId())) {
            duplicates++;
            return;
        }
        var now = Instant.now();
        var at = event.occurredAt() == null ? now : event.occurredAt();
        switch (event.type()) {
            case ONU_DOWN -> {
                if (event.customerId() == null || topology.customer(event.customerId()) == null) return;
                var reason = event.reason() == null ? DownReason.UNKNOWN : event.reason();
                var state = offline.computeIfAbsent(event.customerId(), id -> new Offline(reason, at));
                if (state.incidentId == null) {
                    var incident = incidents.coveringIncident(event.customerId(), state.reason);
                    if (incident != null) assign(event.customerId(), state, incident);
                }
            }
            case ONU_UP -> {
                var state = offline.remove(event.customerId());
                if (state != null && state.incidentId != null) incidents.restored(state.incidentId, event.customerId());
            }
            case EQUIPMENT_ALARM -> alarms.put(event.nodeId(), at);
            case EQUIPMENT_CLEAR -> alarms.remove(event.nodeId());
            case CUSTOMER_CONTACT -> {
                var state = offline.get(event.customerId());
                ActiveIncident incident = null;
                if (state != null && state.incidentId != null) {
                    incident = incidents.active().stream().filter(i -> i.id().equals(state.incidentId)).findFirst().orElse(null);
                }
                if (incident == null) {
                    incident = incidents.active().stream().filter(i -> i.members().contains(event.customerId())).findFirst().orElse(null);
                }
                incidents.recordContact(event, incident, state != null, state != null && state.isolated, now);
            }
            default -> { }
        }
    }

    private void assign(String customerId, Offline state, ActiveIncident incident) {
        state.incidentId = incident.id();
        state.isolated = false;
        incidents.attach(incident, customerId, state.reason);
    }

    @Scheduled(fixedDelay = 2000, initialDelay = 5000)
    public synchronized void evaluate() {
        evaluateAt(Instant.now());
    }

    synchronized void evaluateAt(Instant now) {
        if (!running) return;
        attachToActiveIncidents();
        openNewIncidents(now);
        classifyIsolated(now);
        incidents.flush(now, alarms.keySet(), settings.resolveRatio());
    }

    private void attachToActiveIncidents() {
        for (var entry : offline.entrySet()) {
            var state = entry.getValue();
            if (state.isolated) continue; // isolated outages stay individual tickets
            if (state.incidentId != null && incidents.active().stream().anyMatch(i -> i.id().equals(state.incidentId))) continue;
            state.incidentId = null;
            var incident = incidents.coveringIncident(entry.getKey(), state.reason);
            if (incident != null) assign(entry.getKey(), state, incident);
        }
    }

    private void openNewIncidents(Instant now) {
        var nodeIds = new LinkedHashSet<String>();
        offline.keySet().forEach(customerId -> nodeIds.addAll(topology.containers(customerId)));
        var candidates = new ArrayList<Candidate>();
        for (var nodeId : nodeIds) {
            var candidate = candidate(topology.node(nodeId), now);
            if (candidate != null) candidates.add(candidate);
        }
        candidates.sort(Comparator.comparingInt((Candidate c) -> c.node().customerIds().size()).reversed());

        var claimedByCause = new EnumMap<FaultCause, Set<String>>(FaultCause.class);
        for (var candidate : candidates) {
            log.info("cand {} cause={} settled={} offline={}", candidate.node().id(), candidate.cause(),
                    candidate.settled(), candidate.offlineIds().size());
            var claimed = claimedByCause.computeIfAbsent(candidate.cause(), cause -> new HashSet<>());
            if (claimed.containsAll(candidate.offlineIds())) continue;
            if (candidate.unassigned().isEmpty() && candidate.children().isEmpty()) continue;
            var coveredByActive = incidents.active().stream().anyMatch(incident ->
                    incident.root().id().equals(candidate.node().id())
                            || (candidate.node().type() != NodeType.AREA && incident.root().type() != NodeType.AREA
                            && topology.isTreeAncestorOrSelf(incident.root().id(), candidate.node().id())));
            if (coveredByActive) continue;
            // A larger candidate may still absorb a smaller candidate of the same cause.
            claimed.addAll(candidate.offlineIds());
            if (!candidate.settled()) continue; // wait: a larger failure may still be arriving

            var incident = incidents.open(candidate.node(), candidate.cause(), candidate.unassigned(), candidate.children(), candidate.firstAt(), now);
            for (var customerId : incident.members()) {
                var state = offline.get(customerId);
                if (state != null) {
                    state.incidentId = incident.id();
                    state.isolated = false;
                }
            }
        }
    }

    private Candidate candidate(Node node, Instant now) {
        if (node == null) return null;
        var offlineIds = new LinkedHashSet<String>();
        var reasons = new EnumMap<DownReason, Integer>(DownReason.class);
        var unassigned = new LinkedHashMap<String, DownReason>();
        Instant first = null;
        Instant last = null;
        for (var customerId : node.customerIds()) {
            var state = offline.get(customerId);
            // Isolated outages are individual tickets: they never count towards a massive failure,
            // never sway its probable cause and are never attached to the incident it opens.
            if (state == null || state.isolated) continue;
            offlineIds.add(customerId);
            reasons.merge(state.reason, 1, Integer::sum);
            if (state.incidentId == null) unassigned.put(customerId, state.reason);
            if (first == null || state.since.isBefore(first)) first = state.since;
            if (state.incidentId == null && (last == null || state.since.isAfter(last))) {
                last = state.since;
            }
        }
        var count = offlineIds.size();
        var ratio = (double) count / node.customerIds().size();
        var threshold = node.type() == NodeType.AREA ? settings.areaRatio() : settings.treeRatio();
        if (count < settings.minCustomers() || ratio < threshold) return null;

        var cause = probableCause(node, reasons);
        if (!validRoot(cause, node)) return null;

        var children = new ArrayList<ActiveIncident>();
        if (node.type() != NodeType.AREA) {
            for (var incident : incidents.active()) {
                var root = incident.root();
                if (root.type() != NodeType.AREA && !root.id().equals(node.id()) && topology.isTreeAncestorOrSelf(node.id(), root.id())) {
                    children.add(incident);
                }
            }
        }
        var settled = last == null || Duration.between(last, now).toSeconds() >= settings.settleSeconds();
        return new Candidate(node, cause, settled, first, unassigned, children, offlineIds);
    }

    private FaultCause probableCause(Node node, Map<DownReason, Integer> reasons) {
        if (node.type() != NodeType.AREA) {
            for (var alarmed : alarms.keySet()) {
                if (topology.isTreeAncestorOrSelf(alarmed, node.id())) return FaultCause.EQUIPMENT_FAILURE;
            }
        }
        var majority = reasons.entrySet().stream().max(Map.Entry.comparingByValue()).map(Map.Entry::getKey).orElse(DownReason.UNKNOWN);
        return switch (majority) {
            case DYING_GASP -> FaultCause.POWER_OUTAGE;
            case LOS -> FaultCause.FIBER_CUT;
            case UNKNOWN -> FaultCause.UNKNOWN;
        };
    }

    private boolean validRoot(FaultCause cause, Node node) {
        return switch (cause) {
            case POWER_OUTAGE -> node.type() == NodeType.AREA;
            case FIBER_CUT -> node.type() != NodeType.AREA;
            case EQUIPMENT_FAILURE -> alarms.containsKey(node.id());
            case UNKNOWN -> node.type() == NodeType.PON || node.type() == NodeType.OLT;
        };
    }

    private void classifyIsolated(Instant now) {
        for (var entry : offline.entrySet()) {
            var state = entry.getValue();
            if (state.incidentId != null || state.isolated) continue;
            if (Duration.between(state.since, now).toSeconds() < settings.isolationSeconds()) continue;
            state.isolated = true;
            isolatedOutages++;
            incidents.markIndividual(entry.getKey());
        }
    }

    public synchronized CustomerState customerState(String customerId) {
        var state = offline.get(customerId);
        return state == null
                ? new CustomerState(false, null, null, false)
                : new CustomerState(true, state.reason.name(), state.since, state.isolated);
    }

    public synchronized Stats stats() {
        return new Stats(eventsReceived, telemetry, duplicates, isolatedOutages, offline.size(), alarms.size(), startedAt);
    }
}
