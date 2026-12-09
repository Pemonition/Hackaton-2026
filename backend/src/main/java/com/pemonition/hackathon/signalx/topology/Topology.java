package com.pemonition.hackathon.signalx.topology;

import com.pemonition.hackathon.signalx.SignalxProperties;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Synthetic FTTH topology: OLT -> PON port -> CTO (splitter box) -> customers.
 * Areas are fictitious neighbourhoods (one power feed each). An area takes CTOs from more than one
 * PON, so a power outage and a fiber cut affect different customer sets.
 * The structure is deterministic: the simulator and the detector build the same topology.
 */
public final class Topology {
    public enum NodeType { OLT, PON, CTO, AREA }

    public record Node(String id, NodeType type, String name, String parentId, String areaId, List<String> customerIds) {}

    public record Customer(String id, String name, String phone, String ctoId, String ponId, String oltId, String areaId) {}

    private static final String[] AREA_NAMES = {
            "Vila Aurora", "Jardim das Palmeiras", "Bairro Horizonte", "Vale Verde",
            "Alto da Serra", "Parque das Aguas", "Centro Novo", "Vila Esperanca",
            "Recanto Azul", "Morro do Sol", "Lagoa Clara", "Campo Belo"};

    private final Map<String, Node> nodes = new LinkedHashMap<>();
    private final Map<String, Customer> customers = new LinkedHashMap<>();
    private final Map<String, Set<String>> customerSets = new LinkedHashMap<>();

    private Topology() {}

    public static Topology generate(SignalxProperties properties) {
        var topology = new Topology();
        var areaCount = AREA_NAMES.length;
        var areaCustomers = new LinkedHashMap<String, List<String>>();
        for (var a = 0; a < areaCount; a++) {
            areaCustomers.put(areaId(a), new ArrayList<>());
        }

        var ctoCustomers = new LinkedHashMap<String, List<String>>();
        var ponCustomers = new LinkedHashMap<String, List<String>>();
        var oltCustomers = new LinkedHashMap<String, List<String>>();
        var ponIndex = 0;
        var customerIndex = 0;
        var halfCtos = Math.max(1, properties.ctosPerPon() / 2);
        var totalPons = properties.olts() * properties.ponsPerOlt();

        for (var o = 1; o <= properties.olts(); o++) {
            var oltId = "OLT-%02d".formatted(o);
            oltCustomers.put(oltId, new ArrayList<>());
            for (var p = 1; p <= properties.ponsPerOlt(); p++, ponIndex++) {
                var ponId = "PON-%02d-%02d".formatted(o, p);
                ponCustomers.put(ponId, new ArrayList<>());
                for (var c = 1; c <= properties.ctosPerPon(); c++) {
                    var ctoId = "CTO-%02d-%02d-%02d".formatted(o, p, c);
                    // Each PON is split in two halves; consecutive halves are grouped into areas.
                    var half = 2 * ponIndex + ((c - 1) >= halfCtos ? 1 : 0);
                    var area = (int) (((half + 1L) * areaCount) / (2L * totalPons)) % areaCount;
                    var areaId = areaId(area);
                    var list = new ArrayList<String>();
                    for (var k = 0; k < properties.customersPerCto(); k++) {
                        customerIndex++;
                        var id = "CLI-%05d".formatted(customerIndex);
                        var phone = "(47) 9%04d-%04d".formatted(1000 + (customerIndex * 37) % 9000, customerIndex % 10000);
                        topology.customers.put(id, new Customer(id, "Cliente %05d".formatted(customerIndex), phone, ctoId, ponId, oltId, areaId));
                        list.add(id);
                    }
                    ctoCustomers.put(ctoId, list);
                    topology.nodes.put(ctoId, new Node(ctoId, NodeType.CTO, "CTO %02d-%02d-%02d".formatted(o, p, c), ponId, areaId, List.copyOf(list)));
                    ponCustomers.get(ponId).addAll(list);
                    oltCustomers.get(oltId).addAll(list);
                    areaCustomers.get(areaId).addAll(list);
                }
                topology.nodes.put(ponId, new Node(ponId, NodeType.PON, "Porta PON %02d/%02d".formatted(o, p), oltId, null, List.copyOf(ponCustomers.get(ponId))));
            }
            topology.nodes.put(oltId, new Node(oltId, NodeType.OLT, "OLT %02d".formatted(o), null, null, List.copyOf(oltCustomers.get(oltId))));
        }
        for (var a = 0; a < areaCount; a++) {
            var id = areaId(a);
            topology.nodes.put(id, new Node(id, NodeType.AREA, AREA_NAMES[a], null, id, List.copyOf(areaCustomers.get(id))));
        }
        topology.nodes.values().forEach(node -> topology.customerSets.put(node.id(), new HashSet<>(node.customerIds())));
        return topology;
    }

    private static String areaId(int index) {
        return "AREA-%02d".formatted(index + 1);
    }

    public Node node(String id) {
        return nodes.get(id);
    }

    public Customer customer(String id) {
        return customers.get(id);
    }

    public Map<String, Customer> customers() {
        return Collections.unmodifiableMap(customers);
    }

    public List<Node> nodes(NodeType type) {
        return nodes.values().stream().filter(node -> node.type() == type).toList();
    }

    public String areaName(String areaId) {
        var node = nodes.get(areaId);
        return node == null ? areaId : node.name();
    }

    /** Topology nodes that contain the customer: CTO, PON, OLT and its area. */
    public List<String> containers(String customerId) {
        var customer = customers.get(customerId);
        return customer == null ? List.of() : List.of(customer.ctoId(), customer.ponId(), customer.oltId(), customer.areaId());
    }

    public boolean contains(String nodeId, String customerId) {
        var set = customerSets.get(nodeId);
        return set != null && set.contains(customerId);
    }

    /** True when {@code ancestorId} is {@code nodeId} or one of its parents in the OLT/PON/CTO tree. */
    public boolean isTreeAncestorOrSelf(String ancestorId, String nodeId) {
        var current = nodes.get(nodeId);
        while (current != null) {
            if (current.id().equals(ancestorId)) return true;
            current = current.parentId() == null ? null : nodes.get(current.parentId());
        }
        return false;
    }

    /** Share of the smaller node's customers that also belong to the other node (0..1). */
    public double overlap(String nodeA, String nodeB) {
        var a = customerSets.get(nodeA);
        var b = customerSets.get(nodeB);
        if (a == null || b == null || a.isEmpty() || b.isEmpty()) return 0;
        var small = a.size() <= b.size() ? a : b;
        var large = small == a ? b : a;
        var shared = small.stream().filter(large::contains).count();
        return (double) shared / small.size();
    }
}
