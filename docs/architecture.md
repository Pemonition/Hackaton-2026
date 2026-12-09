# Team architecture and alignment

- Date: 2026-12-08
- Status: Working baseline; product and persistence decisions remain open.
- Source: team-provided group notes and repository inspection. The official challenge statement is not used here.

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

The team name is **SignalX** (registered on Akademos as team EQ7), and the team logo reads `SignalX — Intelligent Signal & Fault Detection`. `SentinelNet` was an earlier draft team name and is no longer used. The solution name registered by the team on Akademos is **Red Signal Alert** (RSA), which also names the Figma screen prototype; `Red Zone` and `Red Signal` were earlier candidates. Whole-team confirmation of the solution name is tracked in Issue #4.

## Working product direction — not a specification

The group discussed capturing a high volume of incidents in real time, correlating incidents that may have one cause, and ordering or standardizing them. This is a working direction only. The team has not recorded the incident source, event fields, correlation method, ordering meaning, product flow, or acceptance criteria. Do not build domain endpoints or data models from these phrases alone.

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

The group role descriptions refer to SQL Server for Vitor and Bernardo, while the current repository and deployed service use PostgreSQL on Neon. The notes do not explicitly decide whether SQL Server is required or whether Neon/PostgreSQL remains the target. Keep the existing service intact until the team records one choice. A database-engine change affects the driver, connection configuration, migrations, local compose setup, and deployment plan.

## Hugo's first architecture task

Keep the actual Flutter → Java API → database boundary documented, get the database engine confirmed with the team before adding persistence-specific product work, then define only the API contract needed for the agreed demo flow.

### Open decisions to capture

- Whole-team confirmation of the solution name (Red Signal Alert) and the product description.
- First demo flow and the meaning of incident correlation and ordering.
- Incident source and minimum data fields.
- SQL Server versus the existing Neon/PostgreSQL setup.
- Flutter platform target and API base-URL configuration for development/demo.
- Who owns the presentation slides; the group explicitly left this undecided for later.
