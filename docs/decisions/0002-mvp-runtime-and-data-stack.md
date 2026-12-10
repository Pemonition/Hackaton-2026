# ADR 0002: MVP runtime, queue and database

- Date: 2026-12-09
- Status: Accepted and implemented in PR #17 (merged 2026-12-09). The database engine (PostgreSQL vs SQL Server) is still open for team confirmation in Issue #2.
- Inputs: the team's own interpretation in the Day 02 daily minutes (Ata Dia 02) and Hugo's goal statement. Correction (2026-12-09): an earlier version of this line said the official challenge document was not processed by AI tools. That was not accurate: the statement was pasted into an AI assistant to organize requirements (PR #16), against the organizer's instruction. See `docs/ai-usage.md`.

## Context

The team's minutes describe the planned MVP in its own words:

- Distinguish isolated outages from massive failures, and handle customer contacts that arrive late without duplicating incidents.
- Integrate a network simulator, an event queue, a Java backend (REST API and detection), a database, a Flutter panel, and Docker Compose.
- Standardize the event and contact format so the queue and the detector can correlate them.
- Focus on the complete MVP flow before optional extras.

Hugo's goal: a visual, simple, intuitive, and functional prototype that shows how massive network failures are detected and affected customers are notified.

Constraints: three working sessions remain (2026-12-09 to 2026-12-11); demo machines are student laptops; no credentials in Git.

## Decision (proposed)

1. **Docker Compose is the official way to run the MVP.** One `docker compose up --build` starts every service. The Render deployment is a secondary showcase, updated only if time allows.
2. **Keep PostgreSQL** (already in Compose, Flyway, CI, and Render/Neon). Do not migrate to SQL Server unless the team identifies a hard requirement for it.
3. **RabbitMQ** is the queue between the simulator and the detector (Spring AMQP; its management UI makes the message flow visible during the demo).
4. **Two Java services, not more:**
   - `simulator`: generates network events and customer contacts from a configurable seed, so a demo scenario can be repeated, and publishes them to RabbitMQ.
   - `api` (the existing Spring Boot app): consumes events, runs detection and correlation, manages incidents, records simulated customer notifications, and serves the REST API.
5. **Flutter web panel** reads the REST API by polling every 2–3 seconds. Server-sent events are an optional improvement after the flow works end to end.
6. **Event contract first.** A versioned JSON contract for network events and customer contacts (`docs/event-contract.md`) (to be added after this ADR is accepted) is agreed before parallel work starts, so every person can work against it with mocks.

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

The team fills this in after reading the challenge document itself. Any row marked "contradicts" changes this ADR before it is accepted.

| Decision | Document requires / allows / does not mention / contradicts | Notes |
|---|---|---|
| Docker Compose as the official run path | | |
| Java for the detector and simulator | | |
| RabbitMQ as the event queue | | |
| PostgreSQL as the database | | |
| Flutter web panel | | |
| Repository access for the judges | | |
| Data used by the simulator | | |

## Consequences

- The Akademos architecture entry and the minutes must be corrected from SQL Server to PostgreSQL if this is accepted.
- If the team chooses SQL Server instead, decide by the start of 2026-12-09 and migrate on a branch before domain tables are added.
- RabbitMQ and the simulator run only in Compose. Showing them on Render would need a hosted broker; that is out of scope unless time remains.
- Domain tables and endpoints follow the event contract and the team's interpretation; they are added as new Flyway migrations.
