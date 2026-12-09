# SignalX — massive fault detection for fiber networks

SignalX detects massive failures in a simulated FTTH (fiber) network, groups every alarm and customer
contact of one failure into a single incident, notifies the affected customers (simulated) and gives the
support desk the message to relay. Team SignalX, Hackathon 2026.

All data is synthetic: a fictitious topology of ~3,000 customers generated from a fixed seed.

## Run it (one command)

Requirements: Docker Desktop.

```powershell
docker compose up --build
```

| What | URL |
|---|---|
| Operation panel (Flutter web) + API | http://localhost:8080 |
| RabbitMQ management (queue traffic) | http://localhost:15672 (user/password from `.env.example`) |
| PostgreSQL | localhost:5432 (bound to this machine only) |

The panel calls the origin that serves it, so it also opens from another device on the same network at
`http://<this-machine-ip>:8080`. If a port is already taken, change `SIGNALX_PORT`, `DB_PORT`, `RABBITMQ_PORT`
or `RABBITMQ_UI_PORT` in `.env`.

Create an account on the sign-in screen (any email, password with 12+ characters), or set
`SIGNALX_DEMO_EMAIL` and `SIGNALX_DEMO_PASSWORD` in your local `.env` to have a shared demo account created at
startup (the password never goes into the repository). Then use the panel:

1. **Incidentes** — active incidents, probable cause, affected area, impacted customers, timeline.
2. **Atendimento** — type a customer code (e.g. `42` or `CLI-00042`): is the customer in an active incident, and what to tell them.
3. **Simulador** — inject a failure live: type (fiber cut, power outage, equipment failure) and place (CTO, PON port, OLT or area). The judges can choose both.
4. **Métricas** — detection time, faults detected, false alarms, cause accuracy and the share of customer contacts that arrived after the notice.

The simulator also creates massive failures by itself every ~2.5 minutes. Set `SIGNALX_AUTO_MASSIVE=false`
to keep only isolated outages and drive the demo from the panel. `SIGNALX_SEED` changes the scenario;
the same seed replays the same scripted events (manual injections use their own random stream, so they never
shift the seeded scenario). Copying `.env.example` to `.env` is optional. **Métricas** counts only the current
session, since the API started.

Reset the demo data: `docker compose down -v` (drops the database volume).

## Architecture

```mermaid
flowchart LR
  S[simulator<br/>Java, seeded] -->|signalx.network<br/>events + contacts| Q[(RabbitMQ)]
  S -->|signalx.truth<br/>ground truth| Q
  Q --> D[api: detector]
  D --> I[incident service<br/>timeline + notices]
  I --> P[(PostgreSQL<br/>Flyway)]
  Q -->|truth| M[metrics]
  M --> P
  W[Flutter web panel] -->|REST + JWT, polling 3 s| R[api: REST]
  R --> P
  R -->|signalx.control<br/>fault injection| Q --> S
```

- `simulator` and `api` are the same Java 25 / Spring Boot 3.5 image started with different roles
  (`SIGNALX_SIMULATOR_ENABLED`, `SIGNALX_DETECTOR_ENABLED`). They only talk through the queue.
- Topology: 3 OLTs → 8 PON ports each → 8 CTOs each → 16 customers each (3,072 customers) and 12 fictitious
  areas (one power feed each). An area takes CTOs from several PONs, so a power outage and a fiber cut
  affect different customer sets. Both roles rebuild the same topology from the configuration.
- Message contract: [docs/event-contract.md](docs/event-contract.md).

### Detection rules (`FaultDetector`)

- Every 2 s, each topology node with offline customers is checked. It is a massive-failure candidate when
  ≥ 4 customers are offline and they are ≥ 50% of the node (OLT/PON/CTO) or ≥ 40% of an area.
- Probable cause: an active equipment alarm on the node → **equipment failure**; otherwise the majority ONU
  reason: dying gasp → **power outage** (located by area), loss of signal → **fiber cut** (located in the
  OLT/PON/CTO tree).
- The largest valid node wins, after 3 s without new outages under it, so one failure opens one incident.
  A smaller incident that later turns out to be part of a larger one is merged into it.
- Offline customers that do not form a candidate for 20 s are **isolated outages**: no incident; their
  contacts become individual tickets.
- The incident closes when 90% of its customers are back online (and the equipment alarm cleared).

### Incident rules (`IncidentService`)

- One active incident per failure location (unique index); a customer is linked to an incident once
  (primary key incident + customer); events and contacts carry unique IDs (idempotent consumption).
- New affected customers and late contacts join the open incident and are notified without new tickets.
- Timeline: first signal, detection, notices, customers added, contacts, restoration, normalization notice.
- Notices are simulated (`customer_notifications` table, channel "SMS (simulado)"); nothing is sent.

### Metrics (`DemoMetrics`)

The simulator publishes the ground truth of each injected failure on a separate queue that only the
metrics module reads. An incident matches a failure when they overlap in time and share ≥ 50% of the
smaller customer set. Detection time = incident opened − failure started.

## Repository map and owners

| Area | Path | Owner (team confirms) |
|---|---|---|
| Event contract | `backend/.../signalx/contract`, `docs/event-contract.md` | Hugo, Vitor |
| Simulator | `backend/.../signalx/simulator`, `.../topology` | Alex, Davi |
| Detector | `backend/.../signalx/detection` | Vitor |
| Incidents, notices | `backend/.../signalx/incident` | Davi |
| Database | `backend/src/main/resources/db/migration` | Bernardo |
| REST API | `backend/.../signalx/web` | Vitor, Davi |
| Metrics | `backend/.../signalx/metrics` | Hugo |
| Panel | `frontend/lib/panel` | João |
| Compose, CI, review | `docker-compose.yml`, `.github/` | Hugo |

Work on a branch per change and open a pull request to `main`; CI builds Java, analyzes and builds Flutter,
and builds the container.

## Decisions

See [docs/decisions/](docs/decisions/). Summary: Docker Compose is the official run path; PostgreSQL
(already integrated) instead of SQL Server; RabbitMQ between simulator and detector; detector in Java;
Flutter web panel with polling. The Render preview (`https://hackathon-2026-api.onrender.com`) runs the
same image as one process with an in-memory queue, because Render's free plan has no broker.

## Limitations

- Detection and topology state live in memory in the API; restarting the API closes open incidents.
- Detection thresholds are fixed rules tuned for the synthetic network, not learned from real data.
- No real SMS/WhatsApp; no map, restoration forecast or AI summary yet (optional extras).
- Any registered account can use the panel; there are no roles. Tokens last one hour and live in memory
  (refreshing the browser signs out).
- One simulator instance; manual injections add events on top of the seeded scenario and are not part of the
  replay (they do not change it either). Event ids include the run start time so a restarted simulator is never
  mistaken for duplicates; timing comes from a scheduler, so replays match in content and order, not to the
  millisecond.

## Development

- API only: `docker compose build api`. Flutter: `cd frontend; flutter pub get; flutter analyze`.
- A database change is the next numbered Flyway migration; never edit an applied migration.
- Secrets stay in `.env` (not committed) or the hosting provider. See [docs/deployment.md](docs/deployment.md).
