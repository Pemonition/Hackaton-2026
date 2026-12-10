package com.pemonition.hackathon.signalx.simulator;

import com.pemonition.hackathon.signalx.SignalxProperties;
import com.pemonition.hackathon.signalx.contract.Contract;
import com.pemonition.hackathon.signalx.contract.Contract.ControlCommand;
import com.pemonition.hackathon.signalx.contract.Contract.DownReason;
import com.pemonition.hackathon.signalx.contract.Contract.EventType;
import com.pemonition.hackathon.signalx.contract.Contract.FaultCause;
import com.pemonition.hackathon.signalx.contract.Contract.FaultTruth;
import com.pemonition.hackathon.signalx.contract.Contract.NetworkEvent;
import com.pemonition.hackathon.signalx.queue.EventBus;
import com.pemonition.hackathon.signalx.queue.EventBus.Channel;
import com.pemonition.hackathon.signalx.topology.Topology;
import com.pemonition.hackathon.signalx.topology.Topology.Node;
import com.pemonition.hackathon.signalx.topology.Topology.NodeType;
import jakarta.annotation.PreDestroy;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;

import java.time.Instant;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Random;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;

/**
 * Generates continuous synthetic network activity: telemetry (normal operation), isolated outages and
 * reconnections, massive faults (fiber cut, power outage, equipment failure) and customer contacts that
 * arrive with a delay. All state changes run on one scheduler thread and automatic choices come from
 * one {@link Random} built from the configured seed, while manual injections use a separate
 * {@link Random} so they do not perturb the seeded scenario.
 */
@Component
@ConditionalOnProperty(name = "signalx.simulator.enabled", havingValue = "true")
public class NetworkSimulator {
    private static final Logger log = LoggerFactory.getLogger(NetworkSimulator.class);
    private static final String ISOLATED = "ISOLATED";

    private final Topology topology;
    private final EventBus bus;
    private final SignalxProperties.Simulator settings;
    private final Random random;
    private final Random manualRandom;
    private final List<String> customerIds;
    private final ScheduledExecutorService clock = Executors.newSingleThreadScheduledExecutor(runnable -> {
        var thread = new Thread(runnable, "network-simulator");
        thread.setDaemon(true);
        return thread;
    });

    /** customerId -> ISOLATED or the faultId that keeps the customer offline. */
    private final Map<String, String> offline = new HashMap<>();
    private final Map<String, ActiveFault> faults = new LinkedHashMap<>();
    private final String runId;
    private long sequence;
    private long tick;
    private long nextMassiveAt;
    private int faultCounter;

    private record ActiveFault(FaultTruth truth, List<String> customers) {}

    public NetworkSimulator(Topology topology, EventBus bus, SignalxProperties properties) {
        this.topology = topology;
        this.bus = bus;
        this.settings = properties.simulator();
        this.random = new Random(properties.seed());
        this.manualRandom = new Random(properties.seed() ^ 0x9E3779B97F4A7C15L);
        // The seed fixes the scenario, but ids must stay unique across restarts: the database outlives the
        // process (Render free plan sleeps and redeploys), and fault/contact ids are primary/unique keys.
        this.runId = "s" + Long.toUnsignedString(properties.seed(), 36) + "-" + Long.toString(System.currentTimeMillis(), 36);
        this.customerIds = List.copyOf(topology.customers().keySet());
    }

    String runId() {
        return runId;
    }

    @EventListener(ApplicationReadyEvent.class)
    public void start() {
        bus.subscribe(Channel.CONTROL, ControlCommand.class, command -> clock.execute(() -> handle(command)));
        nextMassiveAt = Math.min(30, settings.autoMassiveEverySeconds());
        clock.scheduleAtFixedRate(this::safeTick, 1, 1, TimeUnit.SECONDS);
        log.info("Network simulator started: {} customers, run {}", customerIds.size(), runId);
    }

    @PreDestroy
    void stop() {
        clock.shutdownNow();
    }

    private void safeTick() {
        try {
            tick();
        } catch (RuntimeException exception) {
            log.error("Simulator tick failed", exception);
        }
    }

    void tick() {
        tick++;
        for (var i = 0; i < settings.telemetryPerSecond(); i++) {
            var customerId = randomCustomer();
            if (!offline.containsKey(customerId)) emit(EventType.TELEMETRY, customerId, null, null);
        }
        if (random.nextDouble() < settings.isolatedPerSecond()) {
            isolatedOutage();
        }
        var autoFaults = faults.values().stream().filter(fault -> "AUTO".equals(fault.truth().origin())).count();
        if (settings.autoMassive() && tick >= nextMassiveAt && autoFaults < 2) {
            randomMassiveFault();
            nextMassiveAt = tick + Math.round(settings.autoMassiveEverySeconds() * (0.7 + 0.6 * random.nextDouble()));
        }
    }

    private void isolatedOutage() {
        var customerId = randomCustomer();
        if (offline.containsKey(customerId)) return;
        var reason = random.nextDouble() < 0.6 ? DownReason.LOS : DownReason.DYING_GASP;
        offline.put(customerId, ISOLATED);
        emit(EventType.ONU_DOWN, customerId, null, reason);
        if (random.nextDouble() < 0.4) {
            later(8_000 + random.nextInt(30_000), () -> emit(EventType.CUSTOMER_CONTACT, customerId, null, null));
        }
        later(20_000 + random.nextInt(70_000), () -> {
            if (ISOLATED.equals(offline.get(customerId))) {
                offline.remove(customerId);
                emit(EventType.ONU_UP, customerId, null, null);
            }
        });
    }

    private void randomMassiveFault() {
        var roll = random.nextInt(3);
        var duration = 60 + random.nextInt(90);
        switch (roll) {
            case 0 -> {
                var type = random.nextDouble() < 0.7 ? NodeType.CTO : NodeType.PON;
                startFault(FaultCause.FIBER_CUT, pick(topology.nodes(type)).id(), "AUTO", duration);
            }
            case 1 -> startFault(FaultCause.POWER_OUTAGE, pick(topology.nodes(NodeType.AREA)).id(), "AUTO", duration);
            default -> {
                var type = random.nextDouble() < 0.75 ? NodeType.PON : NodeType.OLT;
                startFault(FaultCause.EQUIPMENT_FAILURE, pick(topology.nodes(type)).id(), "AUTO", duration);
            }
        }
    }

    void handle(ControlCommand command) {
        try {
            if (ControlCommand.START_FAULT.equals(command.action())) {
                var duration = command.durationSeconds() == null ? settings.manualFaultSeconds() : command.durationSeconds();
                startFault(command.cause(), command.nodeId(), "MANUAL", duration);
            } else if (ControlCommand.END_FAULT.equals(command.action())) {
                endFault(command.faultId());
            }
        } catch (RuntimeException exception) {
            log.warn("Ignored control command {}: {}", command, exception.getMessage());
        }
    }

    /** Valid fault locations, shared with the API validation. */
    public static boolean validLocation(FaultCause cause, NodeType type) {
        return switch (cause) {
            case FIBER_CUT -> type == NodeType.CTO || type == NodeType.PON;
            case POWER_OUTAGE -> type == NodeType.AREA;
            case EQUIPMENT_FAILURE -> type == NodeType.PON || type == NodeType.OLT;
            case UNKNOWN -> false;
        };
    }

    private void startFault(FaultCause cause, String nodeId, String origin, int durationSeconds) {
        var node = topology.node(nodeId);
        if (node == null || cause == null || !validLocation(cause, node.type())) {
            throw new IllegalArgumentException("invalid fault location " + cause + " @ " + nodeId);
        }
        var faultId = "F-%s-%03d".formatted(runId, ++faultCounter);
        var rng = "MANUAL".equals(origin) ? manualRandom : random;
        var reason = switch (cause) {
            case FIBER_CUT -> DownReason.LOS;
            case POWER_OUTAGE -> DownReason.DYING_GASP;
            default -> DownReason.UNKNOWN;
        };
        var affected = new ArrayList<String>();
        for (var customerId : node.customerIds()) {
            if (cause == FaultCause.POWER_OUTAGE && rng.nextDouble() >= settings.powerAffectedShare()) continue;
            var previous = offline.get(customerId);
            if (previous != null && !ISOLATED.equals(previous)) continue; // already in another fault
            affected.add(customerId);
        }
        if (cause == FaultCause.EQUIPMENT_FAILURE) emit(EventType.EQUIPMENT_ALARM, null, nodeId, null);
        for (var customerId : affected) {
            var wasOffline = offline.containsKey(customerId);
            offline.put(customerId, faultId);
            if (!wasOffline) {
                later(rng.nextInt(2_000), () -> {
                    if (faultId.equals(offline.get(customerId))) emit(EventType.ONU_DOWN, customerId, null, reason);
                });
            }
            if (rng.nextDouble() < settings.contactProbability()) {
                var delay = 2_000 + (long) Math.min(110_000, -Math.log(1 - rng.nextDouble()) * 20_000);
                later(delay, () -> emit(EventType.CUSTOMER_CONTACT, customerId, null, null));
            }
        }
        var truth = new FaultTruth(faultId, cause, nodeId, origin, Instant.now(), null, affected.size());
        faults.put(faultId, new ActiveFault(truth, affected));
        bus.publish(Channel.TRUTH, truth);
        later(durationSeconds * 1_000L, () -> endFault(faultId));
        log.info("Fault {} started: {} at {} ({} customers, {}s, {})", faultId, cause, nodeId, affected.size(), durationSeconds, origin);
    }

    private void endFault(String faultId) {
        var fault = faults.remove(faultId);
        if (fault == null) return;
        var truth = fault.truth();
        var rng = "MANUAL".equals(truth.origin()) ? manualRandom : random;
        if (truth.cause() == FaultCause.EQUIPMENT_FAILURE) emit(EventType.EQUIPMENT_CLEAR, null, truth.nodeId(), null);
        for (var customerId : fault.customers()) {
            later(rng.nextInt(3_000), () -> {
                if (faultId.equals(offline.get(customerId))) {
                    offline.remove(customerId);
                    emit(EventType.ONU_UP, customerId, null, null);
                }
            });
        }
        bus.publish(Channel.TRUTH, new FaultTruth(faultId, truth.cause(), truth.nodeId(), truth.origin(), truth.startedAt(), Instant.now(), truth.affectedCustomers()));
        log.info("Fault {} ended", faultId);
    }

    private void emit(EventType type, String customerId, String nodeId, DownReason reason) {
        var eventId = "%s-%d".formatted(runId, ++sequence);
        bus.publish(Channel.NETWORK, new NetworkEvent(Contract.SCHEMA_VERSION, eventId, type, customerId, nodeId, reason, Instant.now()));
    }

    private void later(long delayMillis, Runnable action) {
        clock.schedule(() -> {
            try {
                action.run();
            } catch (RuntimeException exception) {
                log.error("Scheduled simulator action failed", exception);
            }
        }, delayMillis, TimeUnit.MILLISECONDS);
    }

    private String randomCustomer() {
        return customerIds.get(random.nextInt(customerIds.size()));
    }

    private Node pick(List<Node> nodes) {
        return nodes.get(random.nextInt(nodes.size()));
    }
}
