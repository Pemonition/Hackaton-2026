# Changelog

Official versions of SignalX. Numbering and rollback steps: [docs/versioning.md](docs/versioning.md).
Newest first. "Roll back to" is the version (tag) that restores the state before that release.

## v1.3 — 2026-12-11 · Central in the sidebar, AA gray

- Tag: `v1.3` · merge commit of #PR_NUMBER · Roll back to: `v1.2` (revert that merge commit with `git revert -m 1`)
- Database migration: none (frontend only)

Included:
- #PR_NUMBER "Central (extra)" added to the desktop sidebar (it was only in the phone bottom bar).
- Light theme secondary gray `#687580` → `#63707b`: 4.65:1 on the page background (was 4.3:1), meets WCAG AA.

## v1.2 — 2026-12-11 · Dark mode and readable labels

- Tag: `v1.2` · merge commit of #72 · Roll back to: `v1.1` (revert that merge commit with `git revert -m 1`)
- Database migration: none (frontend only)

Included:
- #72 Dark mode with the SignalX palette at night: teal and status colors kept, lightened for text on dark
  surfaces (every text pair ≥ 4.5:1, WCAG AA), fixed fills behind white text, night map tiles. Follows the system by
  default; the sun/moon button in the top bar switches and the choice is remembered. Switching keeps the open tab and
  data.
- Labels from 8–11 px raised to 12 px, uppercase label spacing tightened.

## v1.1 — 2026-12-11 · Live feedback in the panel

- Tag: `v1.1` · merge commit of #70: `7fadf74` · Roll back to: `v1.0` (`git revert -m 1 7fadf74`)
- Database migration: none (frontend only)

Included:
- #70 Motion and feedback so live changes are noticed: detection card in the simulator ("INC-… aberto em 6,9 s",
  *Ver incidente*), new rows/events slide in, counting figures, "Ao vivo / Reconectando…" pill, fade between views,
  skeletons, larger table text, "Copiado ✓", pulse only for new critical items. Fixes: Enter signs in, no double fault
  on double click, plurals, readable network errors.
- Versioning policy and this changelog.

## v1.0 — 2026-12-11 · Official baseline

- Tag: `v1.0` · commit `bb2aa30` · Previous reference: `demo-day-2026-12-11` (`458a84b`)
- Database migrations up to `V2__create_incident_tables.sql`

The first official version: everything presented at Demo Day plus the extras merged the same day.

After Demo Day (in v1.0, not in `demo-day-2026-12-11`):
- #66 Reserved pitch screens for next agents and team dashboards
- #68 Hidden team reference for costs and business model
- #69 Central SignalX — simulated WhatsApp support desk (post-demo extra)
- #67 Red Signal Alert mark and name on the QR card

Demo Day scope (`demo-day-2026-12-11`):
- MVP flow: simulator → RabbitMQ (or in-memory queue) → fault detector → incidents → Flutter panel, PostgreSQL on Neon
  (ADR 0002), deployed on Render.
- Detection and incidents: isolated outages excluded (#52), no duplicate incident/customer (#51), restoration estimate
  (#49), root-cause triage (#54), field order per incident (#65), tickets avoided metric (#64).
- Panel: session kept on reload (#50), state/flow fixes (#53), real-time geographic map with TV mode (#58),
  agents demo and simulated customer view (#57).
- Pitch: script, English presentation, optional videos, official presentation, SignalX logo (#59–#63).
- Infra: hosted RabbitMQ (CloudAMQP) on Render (#41), API start fix (#56).

## Before 1.0

Earlier work (repository setup, team hub, scope and architecture documents, first vertical slice) is in the merged
pull requests up to #48. It has no version number; use `demo-day-2026-12-11` as the oldest supported point.

## Branches not merged (reviewed 2026-12-11)

Kept on GitHub for reference, intentionally left out of `main`:

| Branch | Reason |
|---|---|
| `feat/area-map` | Replaced by the real-time geographic map (#58) |
| `fix/42-isolated-drops` | Issue #42 fixed by #52 |
| `docs/official-challenge-scope` | PR #16 closed by the team |
| `docs/team-alignment-2026-12-08` | Obsolete: the database choice was settled in ADR 0002 |
| `docs/team-naming`, `feat/signalx-team-pitch-hub`, `fix/pitch-route-security` | Already in `main` |
