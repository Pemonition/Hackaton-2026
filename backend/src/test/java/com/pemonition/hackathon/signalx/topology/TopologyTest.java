package com.pemonition.hackathon.signalx.topology;

import com.pemonition.hackathon.signalx.SignalxProperties;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class TopologyTest {
    @Test
    void sameConfigSameTopology() {
        var p = new SignalxProperties(2026, 3, 8, 8, 16, "memory", null, null);
        var a = Topology.generate(p);
        var b = Topology.generate(p);
        assertEquals(3072, a.customers().size());
        assertEquals(12, a.nodes(Topology.NodeType.AREA).size());
        assertEquals(a.customers().keySet(), b.customers().keySet());
        assertEquals(a.customers(), b.customers());
        assertEquals(a.nodes(Topology.NodeType.CTO), b.nodes(Topology.NodeType.CTO));
        assertEquals(a.nodes(Topology.NodeType.PON), b.nodes(Topology.NodeType.PON));
        assertEquals(a.nodes(Topology.NodeType.OLT), b.nodes(Topology.NodeType.OLT));
        assertEquals(a.nodes(Topology.NodeType.AREA), b.nodes(Topology.NodeType.AREA));

        var area = a.node("AREA-01");
        assertTrue(area.latitude() < -26.0 && area.latitude() > -28.0);
        assertTrue(area.longitude() < -48.0 && area.longitude() > -50.0);
        var cto = a.node("CTO-01-01-01");
        assertTrue(cto.latitude() < -26.0 && cto.latitude() > -28.0);
        assertTrue(cto.longitude() < -48.0 && cto.longitude() > -50.0);
    }
}
