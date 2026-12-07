# Hackathon Backend Starter

A small, reusable backend foundation for the 2026 hackathon. The challenge and product are not known yet, so the repository contains only common infrastructure: an ASP.NET Core API, account registration and sign-in, PostgreSQL persistence, health endpoints, container packaging, and a build workflow.

## Included

- .NET 10 Minimal API with ASP.NET Core Identity account endpoints under `/auth`.
- PostgreSQL through EF Core and Npgsql; schema migrations are applied on startup.
- `GET /health/live` for process health and `GET /health/ready` for database readiness.
- `GET /api/me` as a small example of an authenticated route.
- Dockerfile and Docker Compose for local development.
- GitHub Actions compiles the API on pushes and pull requests. Render is configured separately to deploy pushes from its connected branch.

Identity's built-in bearer tokens are opaque tokens, not JWTs. Decide whether the eventual client needs a different identity provider or JWT interoperability before building client integrations.

## Run locally

Requirements: .NET 10 SDK and Docker Desktop.

```powershell
Copy-Item .env.example .env
docker compose up --build
```

The API listens at `http://localhost:8080`; PostgreSQL is available on `localhost:5432`. Compose uses local-only development credentials from `.env.example`. Do not reuse them outside local development.

To run the API outside Docker, start PostgreSQL and set `DB_CONNECTION_STRING` in the shell with `Host=localhost`, then run:

```powershell
dotnet run --project src/Hackathon.Api
```

Useful routes:

- `GET /health/live`
- `GET /health/ready`
- `POST /auth/register`
- `POST /auth/login`
- `POST /auth/refresh`
- `GET /api/me` with `Authorization: Bearer <accessToken>`

The Identity API owns its request and response shapes. See [Microsoft's Identity API documentation](https://learn.microsoft.com/aspnet/core/security/authentication/identity-api-authorization?view=aspnetcore-10.0).

## Deploy

See [docs/deployment.md](docs/deployment.md). The intended path is a private GitHub repository, GitHub Actions build checks, a Render web service built from the root Dockerfile, and a separate Neon PostgreSQL project in the same region. Do not commit connection strings. Render's `DB_CONNECTION_STRING` must be populated from Neon's connection string in the Render secret store.

## Waiting for the challenge brief

Before adding product code, record the official challenge and team decisions in [docs/hackathon-scope.md](docs/hackathon-scope.md). In particular, confirm the product, actors and permissions, core flow, data, integrations, client type, constraints, demo criteria, and whether Identity's built-in tokens are sufficient. Remove or replace example endpoints that do not fit the chosen product.
