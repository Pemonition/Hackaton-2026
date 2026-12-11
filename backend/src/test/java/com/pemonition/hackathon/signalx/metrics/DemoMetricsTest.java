package com.pemonition.hackathon.signalx.metrics;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;

class DemoMetricsTest {
    @Test
    void ticketsAvoidedShareIsAvoidedOverAllContacts() {
        assertEquals(0.75, DemoMetrics.ticketsAvoidedShare(30, 10), 1e-9);
        assertEquals(1.0, DemoMetrics.ticketsAvoidedShare(5, 0), 1e-9);
        assertEquals(0.0, DemoMetrics.ticketsAvoidedShare(0, 4), 1e-9);
    }

    @Test
    void ticketsAvoidedShareIsZeroWithoutContacts() {
        assertEquals(0.0, DemoMetrics.ticketsAvoidedShare(0, 0), 1e-9);
    }
}
