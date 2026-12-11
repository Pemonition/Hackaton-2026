# Local agent bridge (demo only)

An optional bridge for the live presentation: Claude, running on the **presenter's own PC** through the Claude Code
CLI (`claude -p`, his own login), writes a short personalised follow-up for Central SignalX conversations.

- **Strictly additive.** Every customer still gets the instant template reply (peak mode). The local agent only adds
  one extra message, marked "Claude (agente local)" in the panel. If the PC is off or slow, nothing breaks: pending
  items expire after 2 minutes.
- **Off by default.** The backend only queues conversations when `SIGNALX_LOCAL_AGENT_ENABLED=true`.
- **Demo only.** It uses the presenter's Claude Code login on his machine. A real deployment must call the Anthropic
  API with an API key (Claude Haiku), as described in the presentation screen "AI where it pays" and in
  [docs/ai-usage.md](../../docs/ai-usage.md).
- Claude only words facts the system computed (situation, incident, cause, areas, restoration *estimate*, field team,
  SMS, team update). It answers in pt-BR, 1-3 sentences, never promises a time, never asks for passwords or payment.

## How it works

1. Backend (enabled): presenter-typed messages always, and up to `SIGNALX_LOCAL_AGENT_PER_MINUTE` (default 6)
   automatic conversations per minute, go to a bounded queue (max 50).
2. `GET /api/central/local-agent/pending?max=N` claims up to N items (leased 60 s, so two bridges never answer the
   same conversation) with the facts and the chat so far. `max=0` is a heartbeat.
3. The bridge runs `claude -p --model haiku` (prompt on stdin, no tools, no MCP, `--safe-mode`, no session saved),
   45 s timeout per call, then `POST /api/central/local-agent/replies/{conversationId}` `{"text": "..."}`.
4. The panel shows "Agente local: conectado" while the bridge polled in the last 10 s.

Both endpoints use the same JWT as the rest of `/api/**`; the bridge logs in with the demo account.

## Before the presentation (PowerShell, on the presenter's PC)

Requirements: Node 20+, Claude Code CLI logged in (`claude -p --model haiku "oi"` should answer).

```powershell
cd "C:\Users\hugoj\Dev\Hackaton 2026"
$env:SIGNALX_URL = "https://<your-render-backend>.onrender.com"   # or http://localhost:8080
$env:SIGNALX_EMAIL = "<demo account email>"
$env:SIGNALX_PASSWORD = Read-Host "Demo password"                 # stays in this session only
# Optional: $env:CLAUDE_MODEL = "haiku"; $env:CONCURRENCY = "2"; $env:CLAUDE_BIN = "claude"
node tools/local-agent/agent.mjs
```

Leave the window open; Ctrl+C stops it cleanly. The password is never logged or written to disk.

## Enable it on the backend

- Render: in the backend service, set the environment variable `SIGNALX_LOCAL_AGENT_ENABLED=true` (optionally
  `SIGNALX_LOCAL_AGENT_PER_MINUTE=6`) and redeploy. Remove it (or set `false`) after the demo.
- Local: add `SIGNALX_LOCAL_AGENT_ENABLED=true` to `.env` before `docker compose up`.

When the flag is off the endpoints answer 404 and the bridge just logs that the local agent is disabled.
