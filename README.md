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
to keep only isolated outages and drive the demo from the panel. Copying `.env.example` to `.env` is optional.

To replay a scenario cleanly, reset the database first (`docker compose down -v`) so metrics from earlier
runs are cleared, keep the same `SIGNALX_SEED` (default `2026`), and run `docker compose up --build`.
Manual fault injections from the panel use a separate RNG and do not alter the seeded automatic scenario.

### Run it in the cloud (GitHub Codespaces)

Nothing local needed: on GitHub open **Code → Codespaces → Create codespace on main**. The codespace
(`.devcontainer/`) builds and starts the same Compose stack by itself (first build takes a few minutes), then
opens the **Ports** tab: port 8080 is the panel, 15672 the RabbitMQ UI. To show it on another device, right-click
port 8080 → *Port visibility* → *Public*. A codespace stops after inactivity; reopening it runs
`docker compose up -d` again with the data kept.

### Extra after the Demo Day: Central SignalX

The **Central (extra)** screen shows simulated WhatsApp-style chats: customers who contact the operator get a reply
built from the support desk's facts (massive failure, isolated outage, under analysis or online). You can also write
as any customer. It uses fixed templates by default; to let Claude write the messages set `SIGNALX_AI_ENABLED=true`
and `ANTHROPIC_API_KEY` (keep the key in `.env` or the host's secret store). `SIGNALX_CENTRAL_AUTO_PER_MINUTE`
(default 4) limits automatic conversations. See [docs/ai-usage.md](docs/ai-usage.md).
For a live demo, an optional local agent (`SIGNALX_LOCAL_AGENT_ENABLED=true`, off by default) lets Claude on the
presenter's PC add a personalised follow-up; see [tools/local-agent](tools/local-agent/README.md).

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
  ≥ 4 non-isolated customers are offline and they are ≥ 50% of the node (OLT/PON/CTO) or ≥ 40% of an area.
  Customers already classified as isolated do not affect candidate thresholds, probable cause, or incident membership.
- Probable cause: an active equipment alarm on the node → **equipment failure**; otherwise the majority ONU
  reason: dying gasp → **power outage** (located by area), loss of signal → **fiber cut** (located in the
  OLT/PON/CTO tree).
- A larger candidate takes precedence over smaller candidates of the same cause and waits 3 s after the last
  unassigned, non-isolated outage before opening. Candidates of different causes proceed independently.
  Already assigned or isolated outages do not reset the timer. A larger settled candidate can absorb a smaller
  incident in the same OLT/PON/CTO tree.
- Offline customers that do not form a candidate for 20 s are **isolated outages**: no incident; their
  contacts become individual tickets.
- The incident closes when 90% of its customers are back online (and the equipment alarm cleared).

### Incident rules (`IncidentService`)

- One active incident per failure location (unique index); a customer is linked to an incident once
  (primary key incident + customer); events and contacts carry unique IDs (idempotent consumption).
- New affected customers and late contacts join the open incident and are notified without new tickets.
- Timeline: first signal, detection, notices, customers added, contacts, restoration, normalization notice.
- Restoration estimate: while an incident is active, the incident detail and the support lookup return `restoration`: the opening time plus the median duration of the last resolved incidents with the same cause (default `SIGNALX_RESTORATION_DEFAULT_SECONDS` until there are 3 samples). Always shown as an estimate; once late it reads "under review".
- Notices are simulated (`customer_notifications` table, channel "SMS (simulado)"); nothing is sent.

### Triage by root cause (`TriageService`, panel tab "Triagem")

- A triage agent (deterministic rules, no AI) files every support ticket (`customer_contacts`) under the
  root cause the detector found: one group per non-merged incident, including tickets of incidents merged
  into it. Tickets without a group stay in two queues: "Em triagem" (waiting for correlation) and
  "Chamados individuais" (isolated outages, handled one by one).
- A ticket's status follows its group: open while the incident is active, closed when it resolves. One
  action on the group therefore closes all of its tickets; the incident timeline records how many.
- "Resolver causa raiz" (`POST /api/triage/groups/{incidentId}/resolve`) stands for the field repair: in
  the simulated network it ends the matching fault in the simulator, service returns, the detector
  resolves the incident and every ticket in the group closes with it.
- Triage quality is checked against the simulator's ground truth (`TriageJudge`): a grouped ticket is
  correct when an injected fault covered that customer and matches the group's root; an ungrouped one is
  correct when no fault covered the customer. The board shows the share of correct decisions, tickets
  grouped wrongly and tickets that should have been grouped. No schema change: statuses are derived.
- Follow-up agent (rules, no AI): a grouped ticket is answered with the incident message as soon as it is
  linked. When the group closes, each ticket's customer is checked against the live network state: if the
  customer is still offline the ticket stays open as a post-restoration follow-up (own queue) instead of
  being closed. The board shows average time to first response and to closing per ticket, and the largest
  number of tickets closed by one action.

### Simulated customer view (panel tab "Visão do cliente")

- Pick a synthetic customer (suggestions list customers inside active failures) and see what they see:
  connection status, the proactive notice (simulated SMS), their tickets and the agents' replies.
- "Abrir chamado" publishes the same `CUSTOMER_CONTACT` event the simulator emits
  (`POST /api/portal/customers/{id}/contact`), so the ticket goes through the real detector, triage and
  follow-up agents. Judges can use it as customers during the demo.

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
- One simulator instance; manual injections add events on top of the seeded scenario, so they are not part
  of the replay.

## Development

- API only: `docker compose build api`. Backend tests: `docker run --rm -v "${PWD}/backend:/src" -w /src maven:3.9-eclipse-temurin-25 mvn -q test`.
- Flutter: `cd frontend; flutter pub get; flutter analyze`.
- A database change is the next numbered Flyway migration; never edit an applied migration.
- Secrets stay in `.env` (not committed) or the hosting provider. See [docs/deployment.md](docs/deployment.md).
