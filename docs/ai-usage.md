# How SignalX used AI

The team decided (2026-12-09) to be fully transparent about AI use and to show it in the final
presentation. This page is the source for that slide. Items marked _(confirm)_ need the person named to
confirm or correct them before Demo Day.

## In the product (as presented at Demo Day): none

- SignalX has no AI or machine-learning component at runtime. Detection, probable cause and incident
  grouping are deterministic rules in `FaultDetector` (thresholds, time windows, majority reason), tuned
  for the synthetic network and explainable line by line.
- A restoration estimate exists and uses no AI: the median duration of recently resolved incidents with the same cause (#46). An AI incident summary and a map were optional extras and were not built.
- The "triage agent" that groups support tickets by root cause is also a set of deterministic rules (`TriageService`, `TriageJudge`), not an AI model.

## Post-demo extra: Central SignalX (optional AI)

Added after the Demo Day (tag `demo-day-2026-12-11` marks the presented version).
- A "Central (extra)" screen shows simulated WhatsApp-style chats between synthetic customers and the support desk.
- Every fact in a reply (situation, incident code, cause, affected areas, restoration estimate, whether the SMS was
  sent) comes from the same deterministic lookup as the Atendimento screen. AI never decides anything.
- With `SIGNALX_AI_ENABLED=true` and `ANTHROPIC_API_KEY` set, Claude only writes the text: Claude Haiku 5.5 plays the
  customer, Claude Opus 5.5 (low effort) writes the desk's reply under rules that forbid inventing facts.
- Off by default. Without the flag or key, and on any failure or refusal, fixed templates are used. Messages are
  simulated: nothing is sent to real WhatsApp or SMS. Only synthetic customer data reaches the API.
- Optional, off by default, demo only: with `SIGNALX_LOCAL_AGENT_ENABLED=true`, a local bridge (`tools/local-agent`)
  lets Claude Haiku on the presenter's own PC (Claude Code CLI, his login) add a personalised follow-up after the
  instant template reply. Otherwise templates (or the API path above) answer; real deployments would use an API key.

## In development

| Where | Tool | What it did | Human control |
|---|---|---|---|
| Backend, simulator, detector, panel, Compose, CI | AI coding agents (Claude Code; Codex in early sessions) operated by Hugo | Drafted most of the code and docs in the repository | Hugo reviewed every change; CI (Java build, Flutter analysis/build, Docker build) on every PR; nothing reached `main` without a reviewed PR |
| Commit trail | Git trailer `Co-Authored-By: Claude` | Marks AI-assisted commits from 2026-12-09 on (7 of 20 non-merge commits at the time of writing). Earlier AI-assisted commits do not carry the trailer _(confirm: Hugo)_ | Public in the Git history |
| Teammates' own work | Personal assistants (e.g. ChatGPT/Claude) | To be filled in by each member _(confirm: Alex, Vitor, Bernardo, João, Davi)_ | Mention the tool and purpose in the PR description |

## In team coordination

- Group, Discord and email messages are summarized with Claude into GitHub issues and the team hub's
  source log (`/hub/`); Hugo checks each entry before it is published. Raw messages are not stored.
- AI helped produce the team guide, message drafts, the onboarding video (HyperFrames) and the first
  logo concept (Canva).
- The Figma screens (João) were designed by hand, deliberately avoiding an "AI look" _(confirm: João)_.

## The challenge statement

The team read and discussed the challenge together and defined the problem, the scope and the
decisions first (Day 02 daily minutes). Only after that, on 2026-12-09, Hugo pasted the statement into
an AI assistant to organize what the team had already decided into the requirements and acceptance
checklist recorded in PR #16. The organizers had asked that the challenge document not be processed
by AI tools, so we state this openly. The problem interpretation, decisions and answers presented to
the judges are the team's own, and from 2026-12-09 the team no longer uses the challenge text as AI
input.

## Rules we follow

1. AI proposes; a person decides, reviews and merges.
2. Synthetic data only; no personal data, credentials or raw chats go to AI tools or the repository.
3. Every AI-assisted contribution is declared (commit trailer or PR description).
