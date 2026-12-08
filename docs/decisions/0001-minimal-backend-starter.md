# ADR 0001: Flutter and Java starter

- Date: 2026-12-07
- Status: Accepted

## Context

The team chose Flutter for the client and Java for the API. Product behavior and the domain model remain team-owned decisions.

## Decision

Use a minimal Flutter client shell and a Java 25 / Spring Boot 3.5 API with Spring Security, PostgreSQL, Flyway, Docker, and GitHub Actions. Keep authentication and health checks generic.

## Consequences

- The repository matches the team's selected client and API languages.
- The Flutter shell is not a product demo until the team adds its screens and flow.
- Spring Security validates signed bearer JWTs issued by the API; email delivery, token refresh/revocation, and role-based authorization remain open.
- Render and Neon remain the hosting and database targets; Free plan behavior must be reviewed against the event schedule.
