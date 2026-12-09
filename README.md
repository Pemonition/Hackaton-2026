# Hackathon Starter

A Flutter + Java starter for the hackathon. It provides account registration/sign-in, a protected API profile, health status, and a neutral SignalX workspace preview. The official Unifique challenge requirements and proposed acceptance checklist are in [docs/hackathon-scope.md](docs/hackathon-scope.md).

**Challenge status:** this repository is still a starter, not yet a compliant MVP. It does not yet contain the seeded network simulator, event queue, mass-failure detector, incident lifecycle, simulated notices, support lookup, operations panel, or required scorecard. The current Compose file starts only the API and database, not the full demo. Compose has development-only fallback credentials that must be replaced/removed from the final judging path. Do not present these as implemented.

## Included

- `frontend/`: Flutter web client with sign-in/registration and empty product modules.
- `pitch/`: SignalX team story, pitch, and delivery hub served at `/pitch/` by the Render service.
- `backend/`: Java 25, Spring Boot 3.5, Spring Security, PostgreSQL, and Flyway migrations.
- `GET /health/live` for process health and `GET /health/ready` for database readiness.
- `GET /api/me` as a small example of an authenticated route.
- Dockerfile and Docker Compose for local development.
- GitHub Actions builds Java, analyzes Flutter, builds Flutter web, and builds the production container. Render serves the combined Flutter web app and Java API; Neon hosts PostgreSQL.

## Run locally

Requirements: Docker Desktop.

```powershell
Copy-Item .env.example .env
docker compose up --build
```

The API and Flutter web preview listen at `http://localhost:8080`; PostgreSQL is available on `localhost:5432`. Compose uses local-only development credentials from `.env.example`. Do not reuse them outside local development.

## Flutter client

Requirements: Flutter SDK.

```powershell
cd frontend
flutter pub get
flutter analyze
```

The client uses the same-origin API in production. For a separately run Flutter dev server, build with `--dart-define=API_BASE_URL=http://localhost:8080`; the Java API allows local development origins. The deployed URL is documented in [docs/deployment.md](docs/deployment.md).

## Team pitch and delivery hub

Open `/pitch/` on the deployed service for the editable team narrative and project links. The shared source is `pitch/content.json`; team members edit it on a branch and submit a pull request. The page also supports local browser drafts and export to standalone HTML or print/PDF. Browser drafts stay on that device; a merged repository change updates the shared page and Render deployment.

Useful routes:

- `GET /health/live`
- `GET /health/ready`
- `POST /auth/register` — email/password; passwords are hashed with BCrypt.
- `POST /auth/login` — returns a one-hour JWT bearer token.
- `GET /api/me` with `Authorization: Bearer <accessToken>`

`DB_CONNECTION_STRING` accepts a JDBC URL locally or a PostgreSQL URL from Neon. `DB_USERNAME` and `DB_PASSWORD` are used by local Compose. `JWT_SECRET` must contain at least 32 bytes and belongs in the hosting provider's secret store in production.

## Deploy

See [docs/deployment.md](docs/deployment.md). Do not commit connection strings or JWT secrets.

## Official challenge scope

Track official requirements, acceptance criteria, proposals, and open team decisions in [docs/hackathon-scope.md](docs/hackathon-scope.md) and its linked ADRs. Implement product entities and behavior to meet the confirmed MVP flow.

## Authentication prototype

The preview supports email/password registration and sign-in. Passwords must be 12–72 characters and are stored as BCrypt hashes. Access tokens are one-hour JWTs and stay in client memory; refreshing the browser signs the user out. Email verification, password recovery, token revocation, and roles are intentionally not implemented yet. See the open team decisions in GitHub Issues before extending this flow.
