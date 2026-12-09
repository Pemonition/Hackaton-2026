# Team architecture and alignment

- Date: 2026-12-09 (replaces the 2026-12-08 starter description)
- Status: Current. The running system is described in [README.md](../README.md); decisions are in
  [ADR 0002](decisions/0002-mvp-runtime-and-data-stack.md); the message contract is in
  [event-contract.md](event-contract.md).

## Current architecture — verified in code (`main`)

```mermaid
flowchart LR
  S[Simulator<br/>Java, seeded topology] -->|events + contacts| Q[(RabbitMQ)]
  S -->|ground truth| Q
  Q --> D[Detector<br/>rule-based, every 2 s]
  D --> I[Incident service<br/>timeline + simulated notices]
  I --> P[(PostgreSQL + Flyway)]
  Q -->|ground truth| M[Metrics]
  W[Flutter web panel] -->|REST + JWT, polling 3 s| A[Spring Boot REST API]
  A --> P
  A -->|fault injection| Q
```

- One Java 25 / Spring Boot 3.5 image runs as `api` (detector + REST) or `simulator`, selected by
  environment flags. Docker Compose (`docker compose up --build`) runs db, RabbitMQ, api and simulator.
- Render runs the same image as one process with an in-memory queue and Neon PostgreSQL.
- REST API: `/auth/register`, `/auth/login`, `/api/me`, `/api/incidents`, `/api/incidents/{id}`,
  `/api/support/customers/{id}`, `/api/topology`, `/api/simulator/faults` (list, inject, end), `/api/metrics`,
  `/health/live`, `/health/ready`.
- Static pages: Flutter panel at `/`, pitch at `/pitch/`, team hub at `/hub/`.
- Detection, incident and metric rules, and known limitations: see README.

## Team and ownership

The team name is **SignalX** (Akademos team EQ7); the solution is **Red Signal Alert** (RSA). The panel is
web-first (team agreement in the group chat, 2026-12-09). Module owners are listed in README
("Repository map and owners"); per-person work orders are in the team hub.

| Person | Role stated in the group (2026-12-07) | Current module |
|---|---|---|
| Hugo | Technical leadership, architecture, integration and review | Queue, metrics, Compose/CI, review and merge |
| Vitor | Backend and business rules | Detector (#18), REST API |
| Alex | Endpoints, integration, usability review and pitch | Simulator test (#19), demo script (#23) |
| Davi | Backend features and API operations | Incidents validation (#22), REST API |
| João | Flutter screens and API consumption | Panel / Figma (#21) |
| Bernardo | Database, documentation, planning, deployment | Database docs (#20) |

The 2026-12-07 role list mentioned SQL Server; the implementation uses PostgreSQL. The team confirms the
engine in Issue #2.

## Open decisions

- Database engine confirmation (Issue #2).
- Demo account and admin role (Issue #29); session kept on refresh (Issue #28).
- Support lookup fields and manual incident actions (Issue #31).
- Task board: GitHub only or Jira connected to GitHub (Issue #30).
