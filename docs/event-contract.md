# Event contract (schema version 1)

Source of truth in code: `backend/src/main/java/com/pemonition/hackathon/signalx/contract/Contract.java`.
Change both together, and bump `schemaVersion` on breaking changes.

## Queues

| Queue | Producer | Consumer | Payload |
|---|---|---|---|
| `signalx.network` | simulator | detector (api) | `NetworkEvent` |
| `signalx.truth` | simulator | metrics only (api) | `FaultTruth` |
| `signalx.control` | api (panel) | simulator | `ControlCommand` |

Bodies are JSON (`application/json`). Timestamps are ISO-8601 UTC.

## NetworkEvent

```json
{
  "schemaVersion": 1,
  "eventId": "mxflketm-1842",
  "type": "ONU_DOWN",
  "customerId": "CLI-00042",
  "nodeId": null,
  "reason": "LOS",
  "occurredAt": "2026-12-09T03:58:01.332Z"
}
```

| type | Meaning | Fields used |
|---|---|---|
| `TELEMETRY` | Normal operation sample from a customer ONU | customerId |
| `ONU_DOWN` | Customer equipment stopped responding | customerId, reason |
| `ONU_UP` | Customer back online (reconnection) | customerId |
| `EQUIPMENT_ALARM` | Network element alarm (PON port or OLT) | nodeId |
| `EQUIPMENT_CLEAR` | Alarm cleared | nodeId |
| `CUSTOMER_CONTACT` | Customer contacted support (arrives with delay) | customerId |

`reason`: `LOS` (loss of signal, fiber), `DYING_GASP` (power lost at the customer), `UNKNOWN` (OLT cannot see the ONU).

`eventId` is unique per simulator run; consumers ignore repeated IDs.

## FaultTruth

```json
{ "faultId": "F-mxflketm-003", "cause": "EQUIPMENT_FAILURE", "nodeId": "PON-03-04", "origin": "AUTO",
  "startedAt": "...", "endedAt": null, "affectedCustomers": 128 }
```

`cause`: `FIBER_CUT` (CTO or PON), `POWER_OUTAGE` (AREA), `EQUIPMENT_FAILURE` (PON or OLT). Sent at start and again with `endedAt`.

## ControlCommand

```json
{ "action": "START_FAULT", "cause": "FIBER_CUT", "nodeId": "CTO-01-02-03", "faultId": null, "durationSeconds": 120 }
{ "action": "END_FAULT", "faultId": "F-mxflketm-003" }
```

## Node IDs

`OLT-01`, `PON-01-05` (OLT 01, port 05), `CTO-01-05-03` (CTO 3 on that port), `AREA-03`, customers `CLI-00001`…`CLI-03072`.
