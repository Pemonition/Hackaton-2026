# Repository instructions

## Scope
- This repository is a hackathon starter. The challenge, product, users, and business rules are not known yet.
- Keep the backend small until the official brief and team decisions are available.
- Do not invent product screens, domain entities, roles, integrations, or acceptance criteria.

## Stack and conventions
- ASP.NET Core 10 Minimal API, ASP.NET Core Identity, Entity Framework Core, PostgreSQL, Docker, and Render.
- Use English for code and repository documentation.
- Follow Conventional Commits and work on branches. Do not merge to `main` or deploy without Hugo's explicit approval.
- Put configuration in environment variables. Never commit credentials or production data.

## Commands
- Local database: `docker compose up --build`
- Build: `dotnet build src/Hackathon.Api/Hackathon.Api.csproj --configuration Release`
- Migrations: `dotnet ef migrations add <Name> --project src/Hackathon.Api --startup-project src/Hackathon.Api`
- Run locally with `DB_CONNECTION_STRING` configured: `dotnet run --project src/Hackathon.Api`

## Security
- Use server-side authorization for protected routes.
- Do not add roles or product permissions until the challenge requires them.
- Keep secrets in local environment variables or the hosting provider's secret store.
