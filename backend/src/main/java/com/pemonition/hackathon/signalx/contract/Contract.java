package com.pemonition.hackathon.signalx.contract;

import java.time.Instant;

/**
 * Message contract shared by the simulator and the detector (schema version 1).
 * See docs/event-contract.md. Change it only together with that document.
 */
public final class Contract {
    public static final int SCHEMA_VERSION = 1;

    private Contract() {}

    public enum EventType { TELEMETRY, ONU_DOWN, ONU_UP, EQUIPMENT_ALARM, EQUIPMENT_CLEAR, CUSTOMER_CONTACT }

    /** Why an ONU (customer equipment) stopped responding, as the OLT reports it. */
    public enum DownReason { LOS, DYING_GASP, UNKNOWN }

    public enum FaultCause {
        FIBER_CUT("Rompimento de fibra"),
        POWER_OUTAGE("Falta de energia"),
        EQUIPMENT_FAILURE("Falha de equipamento"),
        UNKNOWN("Causa indeterminada");

        private final String label;

        FaultCause(String label) {
            this.label = label;
        }

        public String label() {
            return label;
        }
    }

    /** One network or customer-contact event published by the simulator to the NETWORK channel. */
    public record NetworkEvent(
            int schemaVersion,
            String eventId,
            EventType type,
            String customerId,
            String nodeId,
            DownReason reason,
            Instant occurredAt) {}

    /**
     * Ground truth of an injected massive fault (TRUTH channel). Only the metrics module reads it;
     * the detector never uses it to decide anything.
     */
    public record FaultTruth(
            String faultId,
            FaultCause cause,
            String nodeId,
            String origin,
            Instant startedAt,
            Instant endedAt,
            int affectedCustomers) {}

    /** Command from the operation panel to the simulator (CONTROL channel). */
    public record ControlCommand(String action, FaultCause cause, String nodeId, String faultId, Integer durationSeconds) {
        public static final String START_FAULT = "START_FAULT";
        public static final String END_FAULT = "END_FAULT";
    }
}
