package com.pemonition.hackathon.signalx.incident;

import com.pemonition.hackathon.signalx.contract.Contract.DownReason;
import com.pemonition.hackathon.signalx.contract.Contract.FaultCause;
import com.pemonition.hackathon.signalx.topology.Topology;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.jdbc.core.JdbcTemplate;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.contains;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.atLeastOnce;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

class IncidentServiceTest {

    @Test
    void attachingSameCustomerTwicePersistsOnlyOneIncidentCustomerLink() {
        var jdbc = mock(JdbcTemplate.class);
        var topology = mock(Topology.class);
        when(jdbc.queryForObject(anyString(), eq(Long.class))).thenReturn(1L);
        var service = new IncidentService(jdbc, topology);
        var now = Instant.parse("2026-12-09T12:00:00Z");
        var root = new Topology.Node("OLT-01", Topology.NodeType.OLT, "OLT 01", null, null, List.of());
        var incident = service.open(root, FaultCause.FIBER_CUT, Map.of(), List.of(), now, now);

        service.attach(incident, "CLI-00001", DownReason.LOS);
        service.attach(incident, "CLI-00001", DownReason.LOS);
        service.flush(now, Set.of(), 1.0);

        @SuppressWarnings("unchecked")
        var rows = ArgumentCaptor.forClass((Class<List<Object[]>>) (Class<?>) List.class);
        verify(jdbc, atLeastOnce()).batchUpdate(contains("INSERT INTO incident_customers"), rows.capture());
        var persistedRows = rows.getAllValues().stream().flatMap(List::stream).toList();
        assertEquals(1, persistedRows.size(), "the customer should be linked once despite repeated attach calls");
        assertEquals("CLI-00001", persistedRows.getFirst()[1]);
    }
}
