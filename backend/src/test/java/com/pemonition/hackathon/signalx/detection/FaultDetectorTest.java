package com.pemonition.hackathon.signalx.detection;

import com.pemonition.hackathon.signalx.SignalxProperties;
import com.pemonition.hackathon.signalx.contract.Contract;
import com.pemonition.hackathon.signalx.contract.Contract.DownReason;
import com.pemonition.hackathon.signalx.contract.Contract.EventType;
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
import static org.mockito.Mockito.doAnswer;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

class FaultDetectorTest {
    @Test
    void settledChildIsDetectedWhileLargerParentIsStillUnsettledAndLaterAbsorbed() {
        var properties = new SignalxProperties(2026, 3, 8, 8, 16, "memory",
                new SignalxProperties.Simulator(true, 20, 0.25, true, 150, 0.35, 0.85, 120),
                new SignalxProperties.Detector(true, 4, 0.5, 0.4, 3, 20, 0.9));
        var topology = Topology.generate(properties);
        var service = mock(IncidentService.class);
        var bus = mock(EventBus.class);
        var active = new ArrayList<ActiveIncident>();
        when(service.active()).thenReturn(active);

        doAnswer(invocation -> {
            var root = invocation.<Topology.Node>getArgument(0);
            var customers = invocation.<Map<String, DownReason>>getArgument(2);
            var children = invocation.<List<ActiveIncident>>getArgument(3);
            var members = new LinkedHashSet<>(customers.keySet());
            children.forEach(child -> members.addAll(child.members()));
            var incident = mock(ActiveIncident.class);
            when(incident.id()).thenReturn(UUID.randomUUID());
            when(incident.root()).thenReturn(root);
            when(incident.members()).thenReturn(members);
            active.removeAll(children);
            active.add(incident);
            return incident;
        }).when(service).open(any(), any(), anyMap(), anyList(), any(), any());

        var detector = new FaultDetector(topology, service, bus, properties);
        detector.start();

        var base = Instant.parse("2026-12-09T12:00:00Z");
        var firstCto = topology.node("CTO-01-01-01");
        var firstCtoCustomers = firstCto.customerIds();
        var nextId = new AtomicLong();
        firstCtoCustomers.stream().limit(8).forEach(customerId -> down(detector, nextId, customerId, base.minusSeconds(10)));
        topology.node("PON-01-01").customerIds().stream()
                .filter(customerId -> !firstCtoCustomers.contains(customerId))
                .limit(56)
                .forEach(customerId -> down(detector, nextId, customerId, base.minusSeconds(1)));

        detector.evaluateAt(base);

        assertEquals(1, active.size());
        assertEquals(firstCto.id(), active.getFirst().root().id(),
                "the unsettled PON candidate must not claim the settled CTO customers");

        detector.evaluateAt(base.plusSeconds(5));

        assertEquals(1, active.size(), "the settled PON should absorb the already opened CTO incident");
        assertEquals("PON-01-01", active.getFirst().root().id());
        assertTrue(active.getFirst().members().size() >= 64);
    }

    private static void down(FaultDetector detector, AtomicLong eventIds, String customerId, Instant at) {
        detector.onEvent(new NetworkEvent(Contract.SCHEMA_VERSION, "test-" + eventIds.incrementAndGet(),
                EventType.ONU_DOWN, customerId, null, DownReason.LOS, at));
    }
}
