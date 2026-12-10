# Challenge scope

> Update 2026-12-09: the MVP flow is implemented; see README.md (run, architecture, decisions, limitations) and docs/event-contract.md. The fields below remain for the team to confirm.

The team chose Flutter for the client and Java for the API. The client contains a neutral sign-in and workspace preview; the fields below remain for the team to define.

The team-provided discussion includes a working incident-detection direction and role split, but does not yet define a product specification. See [docs/architecture.md](architecture.md) for the evidence boundaries and the unresolved SQL Server versus Neon/PostgreSQL choice. Do not treat the working concept as acceptance criteria.

## Team-owned decisions

- Official challenge statement and judging criteria:
- Chosen product and one-sentence user problem:
- Team members and responsibilities:
- Primary users and roles/permissions:
- Core demo flow and acceptance criteria:
- Data/entities and retention needs:
- External APIs, devices, or services:
- Client platforms and API base URL configuration:
- Privacy, accessibility, offline, or connectivity constraints:
- Authentication requirements (email confirmation, social login, token revocation, or other):
- Demo seed data and reset plan:

## Current boundaries

- The MVP flow is implemented end to end (simulator → RabbitMQ → detector/incidents → Flutter panel); see README.md and docs/architecture.md for the current behavior.
- The Flutter panel calls the origin that serves it unless `API_BASE_URL` is set at build time.
- The Java API provides generic email/password registration, BCrypt password hashes, one-hour JWT bearer tokens, and one protected `/api/me` example.
- Email delivery, email confirmation, password recovery, rate limiting, roles, token refresh/revocation, and external integrations are not configured. Local Flutter dev origins only are allowed by CORS.
- Render Free and Neon Free are the current demo targets; confirm cold-start and quota behavior against the event schedule.
