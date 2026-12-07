# Challenge scope — pending official brief

This starter was prepared before the challenge statement and product decision were available. The fields below intentionally remain open.

## Decide after receiving the brief

- Official challenge statement and judging criteria:
- Chosen product and one-sentence user problem:
- Team members and responsibilities:
- Primary users and roles/permissions:
- Core demo flow and acceptance criteria:
- Data/entities and retention needs:
- External APIs, devices, or services:
- Client type (web, mobile, bot, or other):
- Privacy, accessibility, offline, or connectivity constraints:
- Authentication requirements (email confirmation, social login, JWT interoperability, or other):
- Demo seed data and reset plan:

## Current boundaries

- No product domain model or business rules are included.
- No frontend, billing, email provider, OAuth provider, file storage, or external integration is configured.
- The API uses ASP.NET Core Identity's built-in opaque bearer tokens. These are suitable for a first-party API client; confirm compatibility before choosing a SPA/mobile/third-party authentication architecture.
- Email confirmation and password recovery endpoints exist through Identity, but working email delivery is not configured.
- Rate limits, account lockout policy, CORS origins, data retention, roles, audit needs, and deployment region may need adjustment after the brief.
- Free hosting is intended for a hackathon demo. Confirm cold-start, uptime, quota, and plan limitations before relying on it during judging.
