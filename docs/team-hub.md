# Team hub

Internal team page served by the API at `/hub/` (Render: `https://hackathon-2026-api.onrender.com/hub/`).
It has no login because it holds no secrets and the repository is public; do not put anything there that
cannot be public.

## What it shows

- **Agora no GitHub**: open/closed issues and PRs per person, read live in the browser from the public
  GitHub API (no token, cached 5 minutes per tab to stay under the 60 requests/hour anonymous limit).
- **Ordens de serviço**: per-person goal, files, commands and done criteria.
- **Mural de fontes**: one line per message that reached the team from any channel (group chat, Discord,
  email, class, GitHub), with the resulting action.
- **Como usamos IA**: where AI is and is not used; the count of `main` commits with a
  `Co-Authored-By: Claude` trailer is read live.

## Updating it

Content lives in `hub/hub.json`; edit it on a branch and open a PR. Merging to `main` redeploys Render.

For the mural: paste the incoming message into Claude Code, ask it to summarize the decision/request and
the action, create or update the matching GitHub issue, and append an `updates` entry. A person reviews
the PR. Never commit raw chat text, names outside the team, phone numbers, emails or credentials.
