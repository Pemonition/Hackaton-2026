package com.pemonition.hackathon.signalx.topology;

import com.pemonition.hackathon.signalx.SignalxProperties;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;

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
    }
}
