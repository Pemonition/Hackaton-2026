package com.pemonition.hackathon.signalx;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * SignalX settings. Defaults live in application.properties and can be overridden with
 * environment variables (see .env.example). The simulator and the detector must use the
 * same seed and topology size, because both rebuild the same synthetic topology.
 */
@ConfigurationProperties(prefix = "signalx")
public record SignalxProperties(
        long seed,
        int olts,
        int ponsPerOlt,
        int ctosPerPon,
        int customersPerCto,
        String queue,
        Simulator simulator,
        Detector detector) {

    public record Simulator(
            boolean enabled,
            int telemetryPerSecond,
            double isolatedPerSecond,
            boolean autoMassive,
            int autoMassiveEverySeconds,
            double contactProbability,
            double powerAffectedShare,
            int manualFaultSeconds) {}

    public record Detector(
            boolean enabled,
            int minCustomers,
            double treeRatio,
            double areaRatio,
            int settleSeconds,
            int isolationSeconds,
            double resolveRatio) {}
}
