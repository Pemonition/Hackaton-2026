# Hackathon Starter

A minimal Flutter client shell and Java API foundation for the hackathon. The team has chosen Flutter + Java; the exact product flow and domain model remain for the team to define.

## Included

- `frontend/`: Flutter client shell, with no challenge-specific screens yet.
- `backend/`: Java 25, Spring Boot 3.5, Spring Security, PostgreSQL, and Flyway migrations.
- `GET /health/live` for process health and `GET /health/ready` for database readiness.
- `GET /api/me` as a small example of an authenticated route.
- Dockerfile and Docker Compose for local development.
- GitHub Actions builds the API and analyzes the Flutter shell. Render auto-deploys commits from the configured branch; Neon hosts PostgreSQL.

## Run locally

Requirements: Docker Desktop.

```powershell
Copy-Item .env.example .env
docker compose up --build
```

The API listens at `http://localhost:8080`; PostgreSQL is available on `localhost:5432`. Compose uses local-only development credentials from `.env.example`. Do not reuse them outside local development.

## Flutter client

Requirements: Flutter SDK.

```powershell
cd frontend
flutter pub get
flutter analyze
```

The client is an empty shell until the team defines its own screens and flow. The API base URL should be configured when the client integration is added; the deployed API is documented in [docs/deployment.md](docs/deployment.md).

Useful routes:

- `GET /health/live`
- `GET /health/ready`
- `POST /auth/register` — email/password; passwords are hashed with BCrypt.
- `POST /auth/login` — returns a one-hour JWT bearer token.
- `GET /api/me` with `Authorization: Bearer <accessToken>`

`DB_CONNECTION_STRING` accepts a JDBC URL locally or a PostgreSQL URL from Neon. `DB_USERNAME` and `DB_PASSWORD` are used by local Compose. `JWT_SECRET` must contain at least 32 bytes and belongs in the hosting provider's secret store in production.

## Deploy

See [docs/deployment.md](docs/deployment.md). Do not commit connection strings or JWT secrets.

## Team-defined scope

Record the team's own interpretation and decisions in [docs/hackathon-scope.md](docs/hackathon-scope.md). Keep business entities, authorization roles, and product behavior out of the starter until the team decides them.
