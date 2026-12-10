package com.pemonition.hackathon.signalx.incident;

import com.pemonition.hackathon.signalx.contract.Contract.FaultCause;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

/**
 * Estimates when an active incident will be restored, so the support desk can answer "when will it be back?".
 *
 * <p>The estimate is the incident's opening time plus the median duration of the last resolved incidents with
 * the same probable cause. With too few samples it falls back to a configured default. It is always presented
 * as an estimate: once the expected time has passed, the incident is reported as "under review" instead of
 * showing a time that is already late.</p>
 */
@Component
@ConditionalOnProperty(name = "signalx.detector.enabled", havingValue = "true")
public class RestorationEstimator {
    private static final DateTimeFormatter CLOCK = DateTimeFormatter.ofPattern("HH:mm");

    public enum Basis { HISTORY, DEFAULT }

    /**
     * @param expectedAt    estimated restoration time
     * @param remainingSeconds seconds from now until {@code expectedAt}; 0 when overdue
     * @param overdue       the expected time has already passed
     * @param basis         whether the estimate came from past incidents or from the default
     * @param samples       number of resolved incidents used
     * @param label         short Portuguese text for the panel and the support desk
     */
    public record Estimate(Instant expectedAt, long remainingSeconds, boolean overdue, Basis basis, int samples,
                           String label) {}

    private final JdbcTemplate jdbc;
    private final Clock clock;
    private final Duration defaultDuration;
    private final int minSamples;
    private final int historySize;
    private final ZoneId zone;

    // Two constructors: tell Spring which one to use (the other is for tests).
    @Autowired
    public RestorationEstimator(
            JdbcTemplate jdbc,
            @Value("${signalx.restoration.default-seconds:120}") long defaultSeconds,
            @Value("${signalx.restoration.min-samples:3}") int minSamples,
            @Value("${signalx.restoration.history-size:20}") int historySize,
            @Value("${signalx.restoration.zone:America/Sao_Paulo}") String zone) {
        this(jdbc, Clock.systemUTC(), Duration.ofSeconds(defaultSeconds), minSamples, historySize, ZoneId.of(zone));
    }

    RestorationEstimator(JdbcTemplate jdbc, Clock clock, Duration defaultDuration, int minSamples, int historySize,
                         ZoneId zone) {
        this.jdbc = jdbc;
        this.clock = clock;
        this.defaultDuration = defaultDuration;
        this.minSamples = Math.max(1, minSamples);
        this.historySize = Math.max(this.minSamples, historySize);
        this.zone = zone;
    }

    /** Estimate for an active incident, using the last resolved incidents with the same cause. */
    public Estimate estimate(FaultCause cause, Instant openedAt) {
        var durations = jdbc.queryForList("""
                SELECT extract(epoch FROM resolved_at - opened_at)::bigint FROM incidents
                WHERE status = 'RESOLVED' AND probable_cause = ? AND resolved_at IS NOT NULL
                ORDER BY resolved_at DESC LIMIT ?""", Long.class, cause.name(), historySize);
        return estimate(durations, openedAt, clock.instant());
    }

    /** Pure calculation, kept separate so it can be tested without a database. */
    Estimate estimate(List<Long> pastDurationsSeconds, Instant openedAt, Instant now) {
        var valid = new ArrayList<Long>();
        for (var seconds : pastDurationsSeconds) {
            if (seconds != null && seconds > 0) valid.add(seconds);
        }
        var fromHistory = valid.size() >= minSamples;
        var typical = fromHistory ? Duration.ofSeconds(median(valid)) : defaultDuration;
        var expectedAt = openedAt.plus(typical);
        var remaining = Math.max(0, Duration.between(now, expectedAt).toSeconds());
        var overdue = !now.isBefore(expectedAt);
        var basis = fromHistory ? Basis.HISTORY : Basis.DEFAULT;
        return new Estimate(expectedAt, remaining, overdue, basis, fromHistory ? valid.size() : 0,
                label(expectedAt, remaining, overdue));
    }

    private String label(Instant expectedAt, long remainingSeconds, boolean overdue) {
        if (overdue) return "Previsão em revisão: o reparo está levando mais que o normal.";
        var minutes = Math.max(1, (remainingSeconds + 59) / 60);
        return "Previsão de normalização: por volta das %s (em ~%d min, estimativa)."
                .formatted(CLOCK.format(expectedAt.atZone(zone)), minutes);
    }

    static long median(List<Long> values) {
        var sorted = new ArrayList<>(values);
        Collections.sort(sorted);
        var middle = sorted.size() / 2;
        return sorted.size() % 2 == 1 ? sorted.get(middle) : (sorted.get(middle - 1) + sorted.get(middle)) / 2;
    }
}
