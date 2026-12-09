# ADR 0002: MVP runtime, queue and database

- Date: 2026-12-09
- Status: Proposed — the team confirms or changes it at the start of the 2026-12-09 class session (Issue #2).
- Inputs: the team's own interpretation in the Day 02 daily minutes (Ata Dia 02) and Hugo's goal statement. The official challenge document was not processed by AI tools, per the organizer's instruction; the team checks this proposal against it.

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

## Consequences

- The Akademos architecture entry and the minutes must be corrected from SQL Server to PostgreSQL if this is accepted.
- If the team chooses SQL Server instead, decide by the start of 2026-12-09 and migrate on a branch before domain tables are added.
- RabbitMQ and the simulator run only in Compose. Showing them on Render would need a hosted broker; that is out of scope unless time remains.
- Domain tables and endpoints follow the event contract and the team's interpretation; they are added as new Flyway migrations.
