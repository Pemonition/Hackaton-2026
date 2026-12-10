package com.pemonition.hackathon.signalx.simulator;

import com.pemonition.hackathon.signalx.SignalxProperties;
import com.pemonition.hackathon.signalx.contract.Contract.ControlCommand;
import com.pemonition.hackathon.signalx.contract.Contract.EventType;
import com.pemonition.hackathon.signalx.contract.Contract.FaultCause;
import com.pemonition.hackathon.signalx.contract.Contract.FaultTruth;
import com.pemonition.hackathon.signalx.contract.Contract.NetworkEvent;
import com.pemonition.hackathon.signalx.queue.EventBus;
import com.pemonition.hackathon.signalx.topology.Topology;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import java.util.function.Consumer;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class NetworkSimulatorTest {
    private static final class RecordingBus implements EventBus {
        final List<NetworkEvent> network = new ArrayList<>();
        final List<FaultTruth> truth = new ArrayList<>();

        @Override
        public void publish(Channel channel, Object payload) {
            if (channel == Channel.NETWORK && payload instanceof NetworkEvent event) {
                network.add(event);
            } else if (channel == Channel.TRUTH && payload instanceof FaultTruth faultTruth) {
                truth.add(faultTruth);
            }
        }

        @Override
        public <T> void subscribe(Channel channel, Class<T> type, Consumer<T> handler) {}
    }

    private static SignalxProperties props(long seed, double isolatedPerSecond, boolean autoMassive) {
        var simulator = new SignalxProperties.Simulator(
                true, 5, isolatedPerSecond, autoMassive, 1, 0.5, 0.85, 60);
        return new SignalxProperties(seed, 3, 8, 8, 16, "memory", simulator, null);
    }

    private record EventSignature(String eventId, EventType type, String customerId, String nodeId, Enum<?> reason) {}

    private record TruthSignature(String faultId, FaultCause cause, String nodeId, String origin, int affectedCustomers) {}

    /** Ids carry a per-boot run id; strip it so runs with the same seed compare equal. */
    private static List<EventSignature> eventSignatures(List<NetworkEvent> events, String runId) {
        return events.stream()
                .map(e -> new EventSignature(e.eventId().replace(runId, "RUN"), e.type(), e.customerId(), e.nodeId(), e.reason()))
                .toList();
    }

    private static List<TruthSignature> truthSignatures(List<FaultTruth> truths, String runId) {
        return truths.stream()
                .map(t -> new TruthSignature(t.faultId().replace(runId, "RUN"), t.cause(), t.nodeId(), t.origin(), t.affectedCustomers()))
                .toList();
    }

    @Test
    void sameSeedProducesSameAutomaticEvents() {
        var p1 = props(2026L, 0.35, true);
        var p2 = props(2026L, 0.35, true);
        var pOther = props(2027L, 0.35, true);

        var busA = new RecordingBus();
        var busB = new RecordingBus();
        var simA = new NetworkSimulator(Topology.generate(p1), busA, p1);
        var simB = new NetworkSimulator(Topology.generate(p2), busB, p2);
        var simOther = new NetworkSimulator(Topology.generate(pOther), new RecordingBus(), pOther);

        try {
            assertTrue(simA.runId().startsWith("s1ka-"), simA.runId());
            assertNotEquals(simA.runId().split("-")[0], simOther.runId().split("-")[0]);

            for (var i = 0; i < 15; i++) {
                simA.tick();
                simB.tick();
            }

            assertFalse(busA.network.isEmpty());
            assertFalse(busA.truth.isEmpty());
            assertEquals(eventSignatures(busA.network, simA.runId()), eventSignatures(busB.network, simB.runId()));
            assertEquals(truthSignatures(busA.truth, simA.runId()), truthSignatures(busB.truth, simB.runId()));
        } finally {
            simA.stop();
            simB.stop();
            simOther.stop();
        }
    }

    @Test
    void manualInjectionDoesNotPerturbAutomaticScenario() {
        var p = props(2026L, 0.0, true);
        var topology = Topology.generate(p);
        var busA = new RecordingBus();
        var busB = new RecordingBus();
        var simA = new NetworkSimulator(topology, busA, p);
        var simB = new NetworkSimulator(topology, busB, p);

        try {
            simA.tick();
            simB.tick();

            // Inject a manual power outage on AREA-02 (disjoint from auto faults on AREA-07 / AREA-01)
            // that draws hundreds of random choices from manualRandom.
            simB.handle(new ControlCommand(ControlCommand.START_FAULT, FaultCause.POWER_OUTAGE, "AREA-02", null, 60));

            for (var i = 0; i < 10; i++) {
                simA.tick();
                simB.tick();
            }

            Set<String> area02Customers = Set.copyOf(topology.node("AREA-02").customerIds());
            var telemetryA = busA.network.stream()
                    .filter(e -> e.type() == EventType.TELEMETRY && !area02Customers.contains(e.customerId()))
                    .map(NetworkEvent::customerId)
                    .toList();
            var telemetryB = busB.network.stream()
                    .filter(e -> e.type() == EventType.TELEMETRY && !area02Customers.contains(e.customerId()))
                    .map(NetworkEvent::customerId)
                    .toList();
            assertFalse(telemetryA.isEmpty());
            assertEquals(telemetryA, telemetryB);

            var autoTruthA = busA.truth.stream()
                    .filter(t -> "AUTO".equals(t.origin()))
                    .map(t -> t.cause() + "@" + t.nodeId())
                    .toList();
            var autoTruthB = busB.truth.stream()
                    .filter(t -> "AUTO".equals(t.origin()))
                    .map(t -> t.cause() + "@" + t.nodeId())
                    .toList();
            assertFalse(autoTruthA.isEmpty());
            assertEquals(autoTruthA, autoTruthB);
        } finally {
            simA.stop();
            simB.stop();
        }
    }
}
