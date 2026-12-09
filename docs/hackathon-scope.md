# Official challenge scope and MVP acceptance

- Source: official Unifique challenge text supplied by Hugo on 2026-12-09.
- Status: challenge requirements are authoritative; implementation choices below remain proposals until the team confirms them.
- Product working name: SignalX (team name communicated as SentinelNet; final naming is still a team decision).

## User problem and required outcome

A single fiber-network failure can affect many customers. Simultaneous support requests create duplicate tickets, unnecessary individual technician visits, and delays in finding the cause and affected customers. The MVP must detect a mass failure in a simulated fiber network, create one incident for that failure, notify affected customers, and let operations/support see and explain the active incident.

## Required MVP capabilities

1. **Synthetic network simulator**
   - Model a fictional fiber topology and several thousand customers.
   - Continuously emit normal operation, isolated outages, restorations, fiber cuts, power outages, and equipment failures.
   - Generate customer contacts, including contacts that arrive after an alert has already been sent.
   - Accept a fixed seed so a scenario can be reproduced. The judging panel may choose the failure type and location live.
   - Use synthetic data, or only public datasets explicitly indicated/approved by Unifique. Do not use real subscriber data.

2. **Event queue and detector**
   - Put an event queue between simulator and detector.
   - Implement the detector in Java or C#.
   - Distinguish isolated outages from mass failures, state a probable cause, and identify affected customers.

3. **Incident lifecycle**
   - Create exactly one incident for each underlying failure.
   - Add newly affected customers to that incident without duplicate customer links or duplicate incidents, including when contacts/events arrive late.
   - Keep an ordered timeline and close the incident when service is restored.

4. **Notifications and support lookup**
   - Simulate customer notices when a failure starts and when service normalizes; no real SMS/email integration is required by the challenge.
   - Let support search for a customer, see whether they belong to an active incident, and read the message to relay.

5. **Operations panel**
   - Flutter or web is allowed.
   - Show active incidents, probable failure type, affected area, impacted-customer count, and timeline.
   - Include the support lookup/message flow so the full required workflow is demonstrable.

6. **Runnable delivery**
   - Start the prototype with one Docker Compose command.
   - Keep secrets outside Git.
   - Keep event commit history in the repository and provide a README covering run instructions, architecture, decisions, and limitations.
   - Make the Git repository accessible to the judging panel. The challenge does not say the repository must be public; Hugo must confirm the judge access method before any visibility change or invitation.

## Demo measurements

The Demo Day walkthrough must show the end-to-end flow and report:

- detection time (define whether measured in simulated time or wall-clock time, and use that definition consistently);
- number of mass failures detected;
- number of false alarms;
- cause-classification accuracy;
- percentage of simulated customer contacts that arrived after the initial notice.

**Proposed measurement definitions for team approval:**

- Detection time = detector classification timestamp minus injected failure start timestamp, using the same clock.
- Detected failures = ground-truth mass-failure scenarios matched to an incident.
- False alarms = mass incidents created when the simulator ground truth contains no mass failure.
- Cause accuracy = correctly classified mass incidents divided by all classified ground-truth mass incidents.
- Late-contact percentage = contact events for affected customers received after the first incident notice divided by all simulated contact events for affected customers in that scenario. Preserve event/receive/notice timestamps so this can be computed.

These definitions make the required numbers reproducible; the team can adjust them if the rubric defines another calculation.

## Proposed architecture (implementation choice, not mandated)

The existing repository already uses Java/Spring, PostgreSQL, Flutter Web, and Docker Compose. A low-change design is:

```mermaid
flowchart LR
  S[Java simulator<br/>seeded topology + scenarios] --> Q[(RabbitMQ event queue)]
  Q --> A[Java/Spring detector + incident API]
  A --> D[(PostgreSQL)]
  A --> N[Simulated notices]
  F[Flutter operations + support panel] -->|REST polling| A
```

- Java satisfies the challenge's Java-or-C# detector requirement; RabbitMQ is a proposed implementation of the required queue, not a mandated vendor.
- PostgreSQL is already wired into the starter. The challenge does not mandate SQL Server or any database engine. Keep PostgreSQL unless the team records a concrete reason to switch.
- Compose should include the simulator, broker, API/detector, database, and panel build/runtime, with a single documented command and deterministic seed/scenario controls.
- Keep simulator ground truth separate from detector input. Use ground truth only for score/metrics so the detector cannot read the answer.
- Persist stable IDs, event time, receive time, failure/site/asset, customer association, incident timeline, and notice time. Enforce idempotent event handling and a unique incident/customer association.
- A small REST polling interval is sufficient for the MVP; realtime push is optional.

## Suggested vertical slice and acceptance order

1. **Compose + contract:** define versioned synthetic `NetworkEvent`, `CustomerContact`, `ScenarioTruth`, `Incident`, and `Notification` records; boot the full stack with one command.
2. **Repeatable scenario:** seed a topology with at least 2,000 fictional customers (proposed concrete minimum for “several thousand”); replay one seed and obtain the same event sequence; select a supported fault type and location.
3. **Queue + detection:** route simulator events through the broker; prove an isolated outage does not create a mass incident and a shared upstream fault creates one incident with a probable cause and affected customers.
4. **Lifecycle + late arrivals:** add late customer/contact events to the existing incident exactly once, preserve ordered history, and close on restoration.
5. **Notices + support:** record start and recovery notices; customer search returns active incident status and relay text.
6. **Panel + scorecard:** show active incidents and customer lookup; expose/export the five required demo measurements from ground truth and timestamps.
7. **Submission readiness:** verify the single Compose command, document architecture/decisions/limits in README, keep dated event commits, and confirm judge access.

The 2,000-customer minimum and the exact record shapes are proposed engineering thresholds, not wording imposed by the official challenge; confirm them with the team.

## Optional differentiators (only after all required flow works)

- Map of affected area.
- Estimated restoration time.
- AI-generated incident summary. If attempted, it must support a free or local option and allow provider switching by configuration. This is explicitly optional; it must not delay the required MVP.

## Decisions and blockers for the team

- Confirm RabbitMQ (or another queue) and whether the queue is included in the standard Compose stack.
- Confirm PostgreSQL as the MVP database; the challenge itself does not select SQL Server.
- Define topology hierarchy, mass-failure threshold/correlation window, affected-area meaning, and classification labels.
- Agree on deterministic scenario controls, event/contact timing, and metric formulas above.
- Confirm the support screen/message and operations panel's simplest demo flow.
- Confirm judge repository access. The repository is currently private; do not make it public or grant new external access until Hugo confirms recipients and method.
- Confirm team members' owners and slide/pitch owner; communicated roles remain provisional until each person confirms.

## Current implementation boundary

The repository is still a starter, not a compliant MVP yet. The current code has generic email/password registration, a protected profile route, health checks, Flutter shell placeholders, and PostgreSQL connectivity. The current Compose file starts only the API and database; it does **not** yet implement the required simulator, event queue, mass-failure detector, incident lifecycle, simulated notices, support lookup, operations dashboard, seeded scenarios, one-command full demo, or demo metrics. Compose currently contains development-only fallback credentials; remove committed passwords/keys from the final judging path. Track these as implementation work and do not present starter capabilities as completed challenge requirements.
