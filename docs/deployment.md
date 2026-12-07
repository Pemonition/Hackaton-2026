# Deployment path

## Current target

- GitHub repository: `Pemonition/Hackaton-2026` (private).
- Render: web service built from the root `Dockerfile`, connected to the initial deploy branch with auto-deploy enabled.
- Neon: a separate PostgreSQL project in AWS US East (N. Virginia), matching Render's Virginia region.
- Health check path: `/health/ready`.

The Render secret `DB_CONNECTION_STRING` must hold Neon's PostgreSQL connection string. Never put the value in GitHub Actions, a commit, or this document. The API listens on Render's `PORT` environment variable and binds to `0.0.0.0`.

## GitHub flow

GitHub Actions restores and builds the API for every push and pull request. A connected Render service deploys pushes to its selected branch. After the challenge, Hugo can establish the preferred PR-to-main workflow, change the deploy branch, and enable any branch protection needed for the team.

## Local run

`docker compose up --build` builds the API and starts a local PostgreSQL database. Schema migrations run on API startup. Use `.env.example` only for local development defaults; production secrets belong in Render's environment settings.

## Operational decisions still open

- Whether free-tier cold starts and quotas are acceptable for the judging schedule.
- Whether to use a custom domain or keep the Render URL.
- Email delivery for confirmation and password recovery.
- Database backup/retention and data reset strategy for the demo.
- Whether automatic migrations at startup remain appropriate once multiple API instances or team deploys are involved.
