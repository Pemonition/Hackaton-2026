# ADR 0002: MVP runtime, queue and database

- Date: 2026-12-09
- Status: Proposed — team confirmation is still required before parallel implementation (Issue #2).
- Inputs: official Unifique challenge text supplied by Hugo on 2026-12-09, the team's Day 02 daily minutes (Ata Dia 02), and repository inspection. This ADR proposes implementation choices; only the requirements listed in `docs/hackathon-scope.md` are mandatory.

## Context

The official brief requires the seeded synthetic fiber simulator, queue, Java/C# detector, one incident per failure with idempotent customer aggregation, timeline and recovery closure, simulated notices, customer lookup, operations panel, demo metrics, one-command Compose, README, Git history, and judge access. The team's minutes align with this but do not select every implementation detail:

- Distinguish isolated outages from massive failures, and handle customer contacts that arrive late without duplicating incidents.
- Integrate a network simulator, an event queue, a Java backend (REST API and detection), a database, a Flutter panel, and Docker Compose.
- Standardize the event and contact format so the queue and the detector can correlate them.
- Focus on the complete MVP flow before optional extras.

Hugo's goal: a visual, simple, intuitive, and functional prototype that shows how massive network failures are detected and affected customers are notified.

Constraints: three working sessions remain (2026-12-09 to 2026-12-11); demo machines are student laptops; use synthetic data unless Unifique explicitly indicates an allowed public dataset; no credentials in Git. The repo is private today, while the brief requires judge access; Hugo must confirm the access method.

## Decision (proposed)

1. **Docker Compose is required by the brief.** One documented command must start every service needed for the MVP. Render is a secondary showcase and does not replace the Compose demo.
2. **Keep PostgreSQL as the current proposal** (already in Compose, Flyway, CI, and Render/Neon). The challenge does not mandate a database. Do not migrate to SQL Server without a concrete team decision.
3. **RabbitMQ is the proposed queue** between simulator and detector (Spring AMQP; the management UI can make message flow visible). The brief requires a queue but does not mandate RabbitMQ.
4. **Two Java services, not more, as a low-change proposal.** Java satisfies the allowed Java-or-C# detector requirement; simulator language is not prescribed:
   - `simulator`: generates network events and customer contacts from a configurable seed, so a demo scenario can be repeated, and publishes them to RabbitMQ.
   - `api` (the existing Spring Boot app): consumes events, runs detection and correlation, manages incidents, records simulated customer notifications, and serves the REST API.
5. **Flutter web panel** reads the REST API by polling every 2–3 seconds. Server-sent events are an optional improvement after the flow works end to end.
6. **Event contract first.** Agree on versioned JSON contracts for network events and customer contacts before parallel implementation, so contributors can work against shared mock payloads. Keep simulator ground truth out of detector input and use it only for scoring demo metrics.

## Why PostgreSQL rather than SQL Server

| Criterion | PostgreSQL (current) | SQL Server 2022 container |
|---|---|---|
| Already working | Compose, Flyway, CI, Render/Neon | Needs driver, Flyway module, config, migration and Compose changes (about 2–4 h) |
| Memory in a full Compose stack | Tens of MB | 2 GB minimum (Microsoft requirement), next to RabbitMQ, two JVMs and the web app |
| Image size and startup | Small, starts in seconds | Large image (~1.5 GB), slower first start; must be pre-pulled before the demo |
| Public showcase | Runs on Render + Neon | Render cannot host it; needs Azure SQL or a paid service |
| Team familiarity | Standard SQL; tables, keys, joins and queries carry over | What the backend/database members studied |
| Product features needed | None engine-specific | None engine-specific |

Nothing in the team's interpretation needs an engine-specific feature. The engine does not change what the demo shows; switching costs integration time and laptop memory. Database modeling (tables, relationships, queries) proceeds the same on PostgreSQL.

## Components and data flow

```mermaid
flowchart LR
  S[simulator<br/>Java] -->|network events<br/>customer contacts| Q[(RabbitMQ)]
  Q --> D[api: detector<br/>Spring Boot]
  D --> I[incident service]
  I --> N[simulated customer<br/>notifications]
  I --> P[(PostgreSQL<br/>Flyway)]
  N --> P
  W[Flutter web panel] -->|REST, polling| R[api: REST]
  R --> P
```

| Component | Responsibility | Proposed owner (team confirms) |
|---|---|---|
| Event contract | JSON format for network events and customer contacts, versioned in `docs/` | Hugo, with Vitor |
| `simulator` | Generates events and late customer contacts; publishes to RabbitMQ | Alex, with Davi |
| Detector (in `api`) | Separates isolated outages from massive failures | Vitor |
| Incident service (in `api`) | One incident per failure; links late contacts without duplicates; keeps history | Davi |
| Database | Tables, relationships, queries as Flyway migrations; Compose and README | Bernardo |
| Panel | Flutter web screens from the Figma prototype, first against mock JSON | João |
| Integration and review | Compose skeleton, end-to-end flow, code review | Hugo |

## Data integrity rules

These follow from the team's own minutes (late contacts must not duplicate incidents; standardized events):

- Every event and contact carries a unique ID; the consumer ignores IDs it has already processed (idempotent consumption).
- A customer is linked to an incident at most once (unique constraint on incident + customer).
- Events store both when they happened and when they were received, so late contacts can be attached to the incident that was already open.
- Credentials (database, broker, JWT) come from a local `.env` that is not committed; `.env.example` holds only placeholders.

## Team alignment check

The team confirms the implementation choices below against the supplied official brief. Any contradiction would require revising this ADR before acceptance.

| Decision | Challenge alignment | Notes |
|---|---|---|
| One-command Docker Compose | **Requires** | Compose must start the demonstrable prototype; the exact command belongs in README. |
| Java detector | **Allows** | Detector may be Java or C#. Existing starter already uses Java/Spring. |
| Java simulator | **Does not specify** | Simulator language is open; Java reduces build and contract complexity. |
| RabbitMQ | **Requires a queue; does not specify vendor** | RabbitMQ is a proposal only. |
| PostgreSQL | **Does not specify database** | Existing Compose/Neon setup is viable; SQL Server is not required by the brief. |
| Flutter web panel | **Allows** | Panel may be Flutter or web; existing client is Flutter Web. |
| Repository access for judges | **Requires access** | The brief does not say the repository must be public. Confirm invitations/access method with Hugo and organizers. |
| Synthetic/public data | **Requires constraint** | Use synthetic data or only public datasets indicated by Unifique; no real subscriber data. |
| Fixed seed and live fault selection | **Requires** | Replay a scenario and let the panel choose failure type and location. |
| Demo metrics | **Requires** | Detection time, detected failures, false alarms, cause accuracy, and percentage of contacts received after notice. |
| No committed passwords or keys | **Requires** | Final Compose/demo path must use local ignored config or generated values; current fallback values are development-only but checked into Compose. |

## Consequences

- The Akademos architecture entry and minutes must reflect the official requirements accurately. PostgreSQL remains a team choice, not a challenge requirement.
- If the team chooses SQL Server instead, decide quickly and migrate on a branch before domain tables are added; the challenge does not require that switch.
- RabbitMQ and the simulator run only in Compose. Showing them on Render would need a hosted broker; that is out of scope unless time remains.
- Domain tables and endpoints follow the confirmed event contract and required incident lifecycle; add them as new Flyway migrations.
