# Team architecture and alignment

- Date: 2026-12-09
- Status: Starter baseline verified; official MVP requirements now captured in [docs/hackathon-scope.md](hackathon-scope.md). Implementation choices (broker, database, thresholds, demo flow) still require team confirmation.
- Source: official challenge text supplied by Hugo, team-provided group notes, and repository inspection.

## Team direction and ownership

The team selected Flutter for the client and Java for the API. Flutter/Dart will consume the Java API; Dart remains the client language for client-side work.

The group notes list the following responsibilities. The export does not show individual confirmation from every member, so treat this as the team's communicated role split:

| Person | Responsibility stated in the group |
|---|---|
| Hugo | Technical leadership and architecture; define Java backend structure, coordinate Flutter/API/database integration, review code and integrations, and help resolve technical blockers. |
| Vitor | Backend and business rules; Java/Spring features, data structures, SQL Server connectivity, and functional checks. |
| Alex | Backend endpoints and integration; visual/usability review and pitch presentation. |
| Davi | Backend features and API operations; programming logic, functional checks, and activity organization. |
| João | Flutter screens, navigation, UI components, Java API consumption, and client data integration. |
| Bernardo | Database structure, SQL Server tables/relationships/queries, Java integration, technical documentation, planning, and deployment preparation. |

Hugo shared `SentinelNet` as the team name and a draft team biography. The supplied logo image reads `SignalX — Intelligent Signal & Fault Detection` and received a positive reply, so SignalX is the current working product identity. The conversation also explored `Red Zone`, `Red Signal`, and `Red Signal Alert`; explicit final confirmation of the product name and visual identity is not recorded. SentinelNet is the team name, while SignalX appears to be the solution identity.

## Official product requirement and current implementation gap

The official challenge requires a seeded synthetic fiber-network simulator, an event queue, a Java or C# detector for isolated versus mass failures, one incident per failure, customer aggregation without duplicates, an incident timeline and recovery closure, simulated start/recovery notices, customer-support lookup, an operations panel, reproducible demo metrics, and one-command Docker Compose delivery. The full checklist and proposed acceptance order are in [docs/hackathon-scope.md](hackathon-scope.md).

The group's earlier discussion about capturing many incidents and correlating a shared cause aligns with that requirement, but does not define detector thresholds or product rules. The current Flutter modules remain placeholders and the API has no incident domain behavior yet.

## Current repository architecture — verified in code

```mermaid
flowchart LR
  F[Flutter web preview<br/>Dart; email/password auth] -->|HTTP JSON + bearer JWT| A[Java 25 / Spring Boot API]
  A -->|Spring Data JPA + Flyway| D[PostgreSQL on Neon]
  R[Render web service<br/>single-origin web + API] --> A
```

The current API exposes:

- `POST /auth/register` and `POST /auth/login` for generic email/password accounts.
- `GET /api/me` as a protected JWT example.
- `GET /health/live` and `GET /health/ready` for process and database health.

The Flutter preview calls register/login, then loads `/api/me`, and displays `/health/ready`. Its workspace modules are empty; no incident data, lifecycle, correlation logic, or product rules are implemented. Access tokens stay in client memory for one hour, so refreshing signs out. Email confirmation, password recovery, token revocation, and roles are not implemented. The current backend and hosting configuration use PostgreSQL/Neon; Render deploys the combined Flutter/Java service. These are facts about the starter, not yet a confirmed team decision about the final product database.

## Decision required before persistence work

The group role descriptions refer to SQL Server for Vitor and Bernardo, while the current repository and deployed service use PostgreSQL on Neon. The official challenge does not mandate a database engine; it only permits Java or C# for the detector. PostgreSQL is the lowest-change proposal because Compose, Flyway, CI, and Render/Neon already use it. Keep the database decision open until the team confirms it; changing engines affects the driver, connection configuration, migrations, local Compose setup, and deployment plan.

## Hugo's first architecture task

Keep the starter facts separate from the official requirements. Confirm the broker/database/demo thresholds with the team, then implement the simulator → queue → detector → incident/notice → Flutter support/operations vertical slice described in `docs/hackathon-scope.md`.

### Open decisions to capture

- Final product/solution name and approved logo/description.
- First demo flow and the meaning of incident correlation and ordering.
- Incident source and minimum data fields.
- PostgreSQL versus SQL Server (challenge leaves engine open; current starter is PostgreSQL).
- RabbitMQ versus another broker (the challenge requires a queue, not a particular broker).
- Mass-failure thresholds, correlation window, topology, probable-cause labels, and metric formulas.
- Verify that the judging panel can open the now-public repository; public visibility was approved 2026-12-09.
- Flutter platform target and API base-URL configuration for development/demo.
- Who owns the presentation slides; the group explicitly left this undecided for later.
