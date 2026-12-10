package com.pemonition.hackathon.signalx.web;

import com.pemonition.hackathon.signalx.SignalxProperties;
import com.pemonition.hackathon.signalx.contract.Contract.ControlCommand;
import com.pemonition.hackathon.signalx.contract.Contract.FaultCause;
import com.pemonition.hackathon.signalx.metrics.DemoMetrics;
import com.pemonition.hackathon.signalx.queue.EventBus;
import com.pemonition.hackathon.signalx.queue.EventBus.Channel;
import com.pemonition.hackathon.signalx.simulator.NetworkSimulator;
import com.pemonition.hackathon.signalx.topology.Topology;
import com.pemonition.hackathon.signalx.topology.Topology.NodeType;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

import java.time.Instant;
import java.util.Arrays;
import java.util.List;
import java.util.Map;

/** Topology for the fault picker, live fault injection (the judges choose type and place) and metrics. */
@RestController
@RequestMapping("/api")
@ConditionalOnProperty(name = "signalx.detector.enabled", havingValue = "true")
public class SimulationController {
    private final Topology topology;
    private final EventBus bus;
    private final JdbcTemplate jdbc;
    private final DemoMetrics metrics;
    private final SignalxProperties properties;

    public SimulationController(Topology topology, EventBus bus, JdbcTemplate jdbc, DemoMetrics metrics, SignalxProperties properties) {
        this.topology = topology;
        this.bus = bus;
        this.jdbc = jdbc;
        this.metrics = metrics;
        this.properties = properties;
    }

    public record NodeView(String id, String type, String name, String parentId, String areaId, int customers,
                           double latitude, double longitude) {}

    public record TopologyView(long seed, int customers, Map<String, List<NodeView>> nodes, Map<String, List<String>> validLocations) {}

    public record FaultRequest(@NotNull FaultCause cause, @NotBlank String nodeId, @Min(15) @Max(1800) Integer durationSeconds) {}

    public record FaultView(String faultId, String cause, String causeLabel, String nodeId, String nodeName, String origin,
                            Instant startedAt, Instant endedAt, int affectedCustomers) {}

    @GetMapping("/topology")
    public TopologyView topology() {
        var nodes = new java.util.LinkedHashMap<String, List<NodeView>>();
        for (var type : NodeType.values()) {
            nodes.put(type.name(), topology.nodes(type).stream()
                    .map(n -> new NodeView(n.id(), n.type().name(), n.name(), n.parentId(), n.areaId(),
                            n.customerIds().size(), n.latitude(), n.longitude()))
                    .toList());
        }
        var valid = new java.util.LinkedHashMap<String, List<String>>();
        for (var cause : FaultCause.values()) {
            if (cause == FaultCause.UNKNOWN) continue;
            valid.put(cause.name(), Arrays.stream(NodeType.values()).filter(t -> NetworkSimulator.validLocation(cause, t)).map(Enum::name).toList());
        }
        return new TopologyView(properties.seed(), topology.customers().size(), nodes, valid);
    }

    @GetMapping("/simulator/faults")
    public List<FaultView> faults() {
        return jdbc.query("SELECT * FROM scenario_faults ORDER BY started_at DESC LIMIT 25", (rs, i) -> {
            var cause = FaultCause.valueOf(rs.getString("cause"));
            var node = topology.node(rs.getString("node_id"));
            return new FaultView(rs.getString("fault_id"), cause.name(), cause.label(), rs.getString("node_id"),
                    node == null ? rs.getString("node_id") : node.name(), rs.getString("origin"),
                    rs.getTimestamp("started_at").toInstant(),
                    rs.getTimestamp("ended_at") == null ? null : rs.getTimestamp("ended_at").toInstant(),
                    rs.getInt("affected_customers"));
        });
    }

    @PostMapping("/simulator/faults")
    @ResponseStatus(HttpStatus.ACCEPTED)
    public Map<String, String> inject(@Valid @RequestBody FaultRequest request) {
        var node = topology.node(request.nodeId());
        if (node == null) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Local desconhecido.");
        if (!NetworkSimulator.validLocation(request.cause(), node.type())) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Local inválido para este tipo de falha.");
        }
        bus.publish(Channel.CONTROL, new ControlCommand(ControlCommand.START_FAULT, request.cause(), node.id(), null, request.durationSeconds()));
        return Map.of("status", "queued", "nodeId", node.id(), "cause", request.cause().name());
    }

    @PostMapping("/simulator/faults/{faultId}/end")
    @ResponseStatus(HttpStatus.ACCEPTED)
    public Map<String, String> end(@PathVariable String faultId) {
        bus.publish(Channel.CONTROL, new ControlCommand(ControlCommand.END_FAULT, null, null, faultId, null));
        return Map.of("status", "queued", "faultId", faultId);
    }

    @GetMapping("/metrics")
    public DemoMetrics.Summary metrics() {
        return metrics.summary();
    }
}
