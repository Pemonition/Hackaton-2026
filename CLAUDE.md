# Repository instructions

## Scope
- This repository is a Flutter + Java hackathon starter.
- Keep the API and client shell small until the team defines product requirements and screens.
- Do not invent business entities, roles, integrations, or acceptance criteria.

## Stack and conventions
- Flutter client in `frontend/`.
- Java 25 / Spring Boot 3.5 API in `backend/`.
- PostgreSQL schema changes are Flyway migrations under `backend/src/main/resources/db/migration/`.
- Use English for code and repository documentation.
- Follow Conventional Commits and work on branches. Do not merge to `main` or deploy without Hugo's explicit approval.
- Put configuration in environment variables. Never commit credentials or production data.

## Commands
- Local API + database: `docker compose up --build`
- API build: `docker compose build api`
- Flutter dependencies and analysis: `cd frontend; flutter pub get; flutter analyze`
- Add a database change as the next numbered Flyway migration; do not edit an already-applied migration.

## Security
- Passwords are stored as BCrypt hashes; access tokens are signed JWTs.
- Keep `JWT_SECRET`, database credentials, and any future external API keys in local environment variables or the hosting provider's secret store.
- Use server-side authorization for protected routes.
