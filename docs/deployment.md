# Deployment path

## Current target

- GitHub repository: `Pemonition/Hackaton-2026` (private).
- Render: web service built from the root `Dockerfile`, connected to `feat/backend-starter` with auto-deploy enabled.
- Neon: PostgreSQL project `hackathon-2026` in AWS US East (N. Virginia), matching Render's Virginia region.
- Public API URL: `https://hackathon-2026-api.onrender.com`.

`DB_CONNECTION_STRING` holds Neon's PostgreSQL URL. The Java API converts it to a JDBC URL, removes Neon's pooler hostname for Flyway migrations, and requires TLS. Flyway baselines a non-empty schema at version 0 so the starter's version 1 migration can create its own table while leaving legacy tables untouched. Keep this connection pointed only at the intended application database. `JWT_SECRET` is a random secret of at least 32 bytes. Keep both values in Render's secret environment settings; never commit or print them. Spring binds to Render's `PORT` on `0.0.0.0`.

Render currently uses its default TCP port health probe. The API also exposes `GET /health/live` and `GET /health/ready`; the latter checks database readiness and can be selected as an HTTP health path from Render service settings.

## GitHub flow

GitHub Actions runs a Maven package build and Flutter static analysis on pushes and pull requests. Render deploys commits pushed to `feat/backend-starter`. After the team establishes its workflow, Hugo can choose a PR-to-main process and update the deploy branch.

## Local run

`docker compose up --build` builds the API and starts a local PostgreSQL database. Schema migrations run on API startup. Use `.env.example` only for local development defaults; production secrets belong in Render's environment settings.

## Operational decisions still open

- Whether free-tier cold starts and quotas are acceptable for the judging schedule.
- Whether to use a custom domain or keep the Render URL.
- Email delivery, confirmation, and account recovery.
- Token revocation and authorization roles.
- Database backup/retention and data reset strategy for the demo.
- Whether automatic migrations at startup remain appropriate once multiple API instances or team deploys are involved.
