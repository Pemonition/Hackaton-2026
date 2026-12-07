# ADR 0001: Minimal backend starter

- Date: 2026-12-07
- Status: Accepted for the pre-challenge foundation

## Context

The hackathon repository is empty and the challenge statement, product, team choices, and user flows are not yet known. The course context calls for applying Render and Neon, while the Hugo OS engineering standard defaults API work to .NET and PostgreSQL.

## Decision

Start with ASP.NET Core 10 Minimal API, ASP.NET Core Identity, EF Core/Npgsql, PostgreSQL, Docker, GitHub Actions build validation, and a Render web service connected to a Neon project. Include only authentication, health checks, and one protected identity example route. Keep the challenge-specific scope as an explicit follow-up checklist.

## Consequences

- The base can be adapted to several challenge domains without committing to a product model.
- Identity's default bearer tokens are opaque and require a first-party token client; JWT interoperability or external login may require a different configuration.
- Email delivery and challenge-specific authorization are not configured.
- Free hosting can sleep or reach quotas; validate the actual plan and demo expectations before judging.
- The selected branch is the initial deploy branch until Hugo decides on a PR/main workflow.
