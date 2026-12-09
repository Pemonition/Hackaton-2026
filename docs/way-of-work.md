# Way of work (until Demo Day, 2026-12-11)

## Rules

1. **`main` always runs.** `docker compose up --build` must work on `main` at any time. Render deploys `main`.
2. **One issue = one small change = one branch = one PR.** Nobody pushes to `main`.
3. **Branch names:** `feat/<issue>-short-name`, `fix/<issue>-short-name`, `docs/<issue>-short-name`.
4. **Commits:** Conventional Commits (`feat:`, `fix:`, `docs:`, `test:`, `chore:`).
5. **PR:** link the issue (`Closes #N`), say how you tested it, wait for green CI and one review (Hugo or the module owner). Hugo merges.
6. **Stay in your module** (see the owner table in README.md). Changing the event contract or a migration? Say it in the issue first.
7. **Blocked for more than 30 minutes?** Comment on the issue and ping in the group.
8. **Only synthetic data. No secrets in Git.**

## Finding and creating issues

- Run the demo, open each panel tab and compare it with the challenge checklist (Demo Day metrics, live fault chosen by the judges, README sections).
- Anything wrong, missing or confusing → a GitHub issue with: **what you saw**, **what you expected**, **how to reproduce** (fault type, place, seed).
- Labels: `bug`, `demo-blocker`, `enhancement`, `docs`, and the module (`simulator`, `detector`, `incidents`, `database`, `panel`, `pitch`).
- `demo-blocker` issues come first. Optional extras (map, forecast, AI summary) only after every blocker is closed.

## Daily rhythm (class sessions)

| When | What |
|---|---|
| Start (10 min) | Stand-up: what I finished, what I take now, what blocks me. Pick issues and assign yourself. |
| Middle | Build in branches; PRs as soon as a piece works. |
| 30 min before the end | Merge window: only reviewed, green PRs. Run the full demo on `main`. |
| End | Short daily minutes (date, participants, done, problems, next step) for the Sprint/Daily PDFs. |

## Demo Day checklist

- [ ] One command starts everything (`docker compose up --build`).
- [ ] Judges choose fault type and place → incident appears with cause, area, customers, timeline.
- [ ] Support lookup shows the message to relay.
- [ ] Metrics tab: detection time, faults detected, false alarms, cause accuracy, contacts after notice.
- [ ] README: run, architecture, decisions, limitations.
- [ ] Pitch rehearsed with the live demo and an offline backup (video/screenshots).
