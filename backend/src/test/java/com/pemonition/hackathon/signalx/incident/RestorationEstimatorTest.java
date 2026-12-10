package com.pemonition.hackathon.signalx.incident;

import com.pemonition.hackathon.signalx.incident.RestorationEstimator.Basis;
import org.junit.jupiter.api.Test;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.util.Arrays;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class RestorationEstimatorTest {
    private static final Instant OPENED = Instant.parse("2026-12-11T13:00:00Z"); // 10:00 in São Paulo
    private final RestorationEstimator estimator = new RestorationEstimator(null, Clock.systemUTC(),
            Duration.ofSeconds(120), 3, 20, ZoneId.of("America/Sao_Paulo"));

    @Test
    void usesTheDefaultWhenThereIsNotEnoughHistory() {
        var estimate = estimator.estimate(List.of(300L, 400L), OPENED, OPENED.plusSeconds(30));

        assertEquals(Basis.DEFAULT, estimate.basis());
        assertEquals(0, estimate.samples());
        assertEquals(OPENED.plusSeconds(120), estimate.expectedAt());
        assertEquals(90, estimate.remainingSeconds());
        assertFalse(estimate.overdue());
    }

    @Test
    void usesTheMedianOfPastIncidentsWithTheSameCause() {
        var estimate = estimator.estimate(List.of(100L, 900L, 200L, 300L), OPENED, OPENED.plusSeconds(60));

        assertEquals(Basis.HISTORY, estimate.basis());
        assertEquals(4, estimate.samples());
        assertEquals(OPENED.plusSeconds(250), estimate.expectedAt()); // median of 100, 200, 300, 900
        assertEquals(190, estimate.remainingSeconds());
    }

    @Test
    void ignoresInvalidDurations() {
        var estimate = estimator.estimate(Arrays.asList(null, 0L, -5L, 200L, 200L), OPENED, OPENED);

        assertEquals(Basis.DEFAULT, estimate.basis()); // only two valid samples
    }

    @Test
    void reportsUnderReviewInsteadOfALateTime() {
        var estimate = estimator.estimate(List.of(), OPENED, OPENED.plusSeconds(500));

        assertTrue(estimate.overdue());
        assertEquals(0, estimate.remainingSeconds());
        assertTrue(estimate.label().startsWith("Previsão em revisão"));
    }

    @Test
    void labelShowsLocalTimeAndRoundsMinutesUp() {
        var estimate = estimator.estimate(List.of(), OPENED, OPENED.plusSeconds(30));

        assertEquals("Previsão de normalização: por volta das 10:02 (em ~2 min, estimativa).", estimate.label());
    }

    @Test
    void medianHandlesOddAndEvenSizes() {
        assertEquals(200, RestorationEstimator.median(List.of(300L, 100L, 200L)));
        assertEquals(150, RestorationEstimator.median(List.of(100L, 200L)));
    }
}
