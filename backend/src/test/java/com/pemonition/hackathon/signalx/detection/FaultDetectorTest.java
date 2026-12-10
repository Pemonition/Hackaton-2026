package com.pemonition.hackathon.signalx.detection;

import com.pemonition.hackathon.signalx.SignalxProperties;
import com.pemonition.hackathon.signalx.contract.Contract;
import com.pemonition.hackathon.signalx.contract.Contract.DownReason;
import com.pemonition.hackathon.signalx.contract.Contract.EventType;
import com.pemonition.hackathon.signalx.contract.Contract.FaultCause;
import com.pemonition.hackathon.signalx.contract.Contract.NetworkEvent;
import com.pemonition.hackathon.signalx.incident.IncidentService;
import com.pemonition.hackathon.signalx.incident.IncidentService.ActiveIncident;
import com.pemonition.hackathon.signalx.queue.EventBus;
import com.pemonition.hackathon.signalx.topology.Topology;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicLong;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.ArgumentMatchers.anyMap;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.doAnswer;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

class FaultDetectorTest {
    private record Harness(Topology topology, IncidentService service, ArrayList<ActiveIncident> active,
                           FaultDetector detector) {}

    @Test
    void unsettledLargerCandidateHoldsOnlySmallerCandidatesWithTheSameCause() {
        var harness = harness(defaultProperties());
        var topology = harness.topology();
        var detector = harness.detector();
        var active = harness.active();
        var base = Instant.parse("2026-12-09T12:00:00Z");
        var firstCto = topology.node("CTO-01-01-01");
        var firstCtoCustomers = firstCto.customerIds();
        var nextId = new AtomicLong();

        firstCtoCustomers.stream().limit(8)
                .forEach(id -> down(detector, nextId, id, DownReason.LOS, base.minusSeconds(10)));
        topology.node("PON-01-01").customerIds().stream()
                .filter(id -> !firstCtoCustomers.contains(id))
                .limit(56)
                .forEach(id -> down(detector, nextId, id, DownReason.LOS, base.minusSeconds(1)));

        detector.evaluateAt(base);

        assertTrue(active.isEmpty(), "the unsettled PON must hold its settled CTO candidate of the same cause");

        detector.evaluateAt(base.plusSeconds(5));

        assertEquals(1, active.size());
        assertEquals("PON-01-01", active.getFirst().root().id());
        assertTrue(active.getFirst().members().size() >= 64);
    }

    @Test
    void settledAreaCandidateWithDifferentCauseIsNotHeldByUnsettledPon() {
        var harness = harness(defaultProperties());
        var topology = harness.topology();
        var detector = harness.detector();
        var active = harness.active();
        var base = Instant.parse("2026-12-09T12:00:00Z");
        var nextId = new AtomicLong();
        var pon = topology.node("PON-01-02");
        var ponCustomers = new LinkedHashSet<>(pon.customerIds());
        var area = topology.node(topology.customer(pon.customerIds().getFirst()).areaId());
        var shared = area.customerIds().stream().filter(ponCustomers::contains).toList();
        var additionalAreaCustomers = area.customerIds().stream().filter(id -> !ponCustomers.contains(id)).limit(40).toList();
        var recentPonCustomers = pon.customerIds().stream().filter(id -> !shared.contains(id)).limit(1).toList();

        shared.forEach(id -> down(detector, nextId, id, DownReason.DYING_GASP, base.minusSeconds(10)));
        additionalAreaCustomers.forEach(id -> down(detector, nextId, id, DownReason.DYING_GASP, base.minusSeconds(10)));
        recentPonCustomers.forEach(id -> down(detector, nextId, id, DownReason.DYING_GASP, base.minusSeconds(1)));
        alarm(detector, nextId, pon.id(), base.minusSeconds(10));

        detector.evaluateAt(base);

        assertEquals(1, active.size());
        assertEquals(area.id(), active.getFirst().root().id(),
                "the settled power candidate must proceed while the larger equipment candidate is unsettled");

        detector.evaluateAt(base.plusSeconds(5));

        assertEquals(2, active.size());
        assertTrue(active.stream().anyMatch(incident -> incident.root().id().equals(pon.id())));
        assertTrue(active.stream().anyMatch(incident -> incident.root().id().equals(area.id())));
    }

    @Test
    void isolatedAndAlreadyAssignedCustomersDoNotRestartTheSettlementTimer() {
        var harness = harness(defaultProperties());
        var topology = harness.topology();
        var detector = harness.detector();
        var active = harness.active();
        var base = Instant.parse("2026-12-09T12:00:00Z");
        var nextId = new AtomicLong();
        var firstCto = topology.node("CTO-01-01-01");
        var firstCtoCustomers = firstCto.customerIds();
        var pon = topology.node("PON-01-01");
        var otherCtos = topology.nodes(Topology.NodeType.CTO).stream()
                .filter(cto -> cto.parentId().equals(pon.id()) && !cto.id().equals(firstCto.id()))
                .toList();

        firstCtoCustomers.stream().limit(8)
                .forEach(id -> down(detector, nextId, id, DownReason.LOS, base.minusSeconds(10)));
        detector.evaluateAt(base);
        assertEquals(firstCto.id(), active.getFirst().root().id());

        var isolatedCustomers = otherCtos.stream().flatMap(cto -> cto.customerIds().stream().skip(9).limit(7)).toList();
        isolate(detector, nextId, isolatedCustomers, DownReason.LOS, base.plusSeconds(1));
        assertEquals(isolatedCustomers.size(),
                isolatedCustomers.stream().filter(id -> detector.customerState(id).isolated()).count());

        var faultCustomers = otherCtos.stream().flatMap(cto -> cto.customerIds().stream().limit(7)).toList();
        faultCustomers.forEach(id -> down(detector, nextId, id, DownReason.LOS, base.plusSeconds(5)));
        detector.evaluateAt(base.plusSeconds(21));
        assertEquals(1, active.size(), "isolated drops must not push the PON over the threshold");

        firstCtoCustomers.stream().skip(8)
                .forEach(id -> down(detector, nextId, id, DownReason.LOS, base.plusSeconds(21)));
        detector.evaluateAt(base.plusSeconds(22));

        assertEquals(1, active.size());
        var incident = active.getFirst();
        assertEquals(pon.id(), incident.root().id());
        assertEquals(firstCtoCustomers.size() + faultCustomers.size(), incident.members().size());
        assertTrue(incident.members().size() >= 64);
        assertTrue(isolatedCustomers.stream().noneMatch(incident.members()::contains));
    }

    @Test
    void isolatedDropsDoNotPushANodeOverTheMassiveFailureThreshold() {
        var harness = harness(defaultProperties());
        var topology = harness.topology();
        var detector = harness.detector();
        var active = harness.active();
        var base = Instant.parse("2026-12-09T12:00:00Z");
        var nextId = new AtomicLong();
        var cto = topology.node("CTO-01-01-01");
        var isolatedCustomers = cto.customerIds().stream().limit(5).toList();
        var recentCustomers = cto.customerIds().stream().skip(5).limit(4).toList();

        isolate(detector, nextId, isolatedCustomers, DownReason.LOS, base);
        recentCustomers.forEach(id -> down(detector, nextId, id, DownReason.LOS, base.plusSeconds(1)));
        detector.evaluateAt(base.plusSeconds(5));
        detector.evaluateAt(base.plusSeconds(10));

        assertTrue(active.isEmpty(), "9 of 16 offline only reaches the CTO threshold when isolated drops count");
        assertTrue(isolatedCustomers.stream().allMatch(id -> detector.customerState(id).isolated()));
    }

    @Test
    void isolatedDropsDoNotChangeTheCauseNorJoinANewIncident() {
        var harness = harness(defaultProperties());
        var topology = harness.topology();
        var detector = harness.detector();
        var active = harness.active();
        var base = Instant.parse("2026-12-09T12:00:00Z");
        var nextId = new AtomicLong();
        var area = topology.node(topology.node("CTO-01-01-01").areaId());
        var areaCustomers = area.customerIds();
        var isolatedCount = (int) Math.ceil(areaCustomers.size() * 0.55);
        var isolatedCustomers = areaCustomers.subList(0, isolatedCount);
        var powerCustomers = areaCustomers.subList(isolatedCount, areaCustomers.size());

        isolate(detector, nextId, isolatedCustomers, DownReason.LOS, base);
        powerCustomers.forEach(id -> down(detector, nextId, id, DownReason.DYING_GASP, base.plusSeconds(1)));
        detector.evaluateAt(base.plusSeconds(5));
        detector.evaluateAt(base.plusSeconds(7));

        assertEquals(1, active.size());
        var incident = active.getFirst();
        assertEquals(area.id(), incident.root().id());
        assertEquals(FaultCause.POWER_OUTAGE, incident.cause(),
                "the isolated loss-of-signal majority must not turn the power outage into a fiber cut");
        assertEquals(new LinkedHashSet<>(powerCustomers), incident.members());
        assertTrue(isolatedCustomers.stream().allMatch(id -> detector.customerState(id).isolated()));
    }

    private static Harness harness(SignalxProperties properties) {
        var topology = Topology.generate(properties);
        var service = mock(IncidentService.class);
        var bus = mock(EventBus.class);
        var active = new ArrayList<ActiveIncident>();
        when(service.active()).thenReturn(active);
        when(service.coveringIncident(anyString(), any())).thenAnswer(invocation -> {
            var customerId = invocation.<String>getArgument(0);
            var reason = invocation.<DownReason>getArgument(1);
            return active.stream()
                    .filter(incident -> topology.contains(incident.root().id(), customerId))
                    .filter(incident -> compatible(incident.cause(), reason))
                    .findFirst().orElse(null);
        });
        doAnswer(invocation -> {
            var incidentId = invocation.<ActiveIncident>getArgument(0).id();
            var customerId = invocation.<String>getArgument(1);
            active.stream().filter(incident -> incident.id().equals(incidentId))
                    .findFirst().ifPresent(incident -> incident.members().add(customerId));
            return null;
        }).when(service).attach(any(), anyString(), any());
        doAnswer(invocation -> {
            var root = invocation.<Topology.Node>getArgument(0);
            var customers = invocation.<Map<String, DownReason>>getArgument(2);
            var children = invocation.<List<ActiveIncident>>getArgument(3);
            var members = new LinkedHashSet<>(customers.keySet());
            children.forEach(child -> members.addAll(child.members()));
            var incident = mock(ActiveIncident.class);
            when(incident.id()).thenReturn(UUID.randomUUID());
            when(incident.root()).thenReturn(root);
            when(incident.cause()).thenReturn(invocation.getArgument(1));
            when(incident.members()).thenReturn(members);
            active.removeAll(children);
            active.add(incident);
            return incident;
        }).when(service).open(any(), any(), anyMap(), anyList(), any(), any());

        var detector = new FaultDetector(topology, service, bus, properties);
        detector.start();
        return new Harness(topology, service, active, detector);
    }

    private static SignalxProperties defaultProperties() {
        return new SignalxProperties(2026, 3, 8, 8, 16, "memory",
                new SignalxProperties.Simulator(true, 20, 0.25, true, 150, 0.35, 0.85, 120),
                new SignalxProperties.Detector(true, 4, 0.5, 0.4, 3, 20, 0.9));
    }

    private static boolean compatible(FaultCause cause, DownReason reason) {
        return switch (cause) {
            case POWER_OUTAGE -> reason == DownReason.DYING_GASP;
            case FIBER_CUT -> reason == DownReason.LOS;
            default -> true;
        };
    }

    private static void down(FaultDetector detector, AtomicLong eventIds, String customerId,
                             DownReason reason, Instant at) {
        detector.onEvent(new NetworkEvent(Contract.SCHEMA_VERSION, "test-" + eventIds.incrementAndGet(),
                EventType.ONU_DOWN, customerId, null, reason, at));
    }

    /** Drops each customer on its own and lets the detector classify it as isolated before the next one. */
    private static void isolate(FaultDetector detector, AtomicLong eventIds, List<String> customerIds,
                                DownReason reason, Instant at) {
        for (var customerId : customerIds) {
            down(detector, eventIds, customerId, reason, at.minusSeconds(30));
            detector.evaluateAt(at);
        }
    }

    private static void alarm(FaultDetector detector, AtomicLong eventIds, String nodeId, Instant at) {
        detector.onEvent(new NetworkEvent(Contract.SCHEMA_VERSION, "test-" + eventIds.incrementAndGet(),
                EventType.EQUIPMENT_ALARM, null, nodeId, null, at));
    }
}
