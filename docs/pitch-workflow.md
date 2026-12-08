# SignalX pitch and delivery hub

The shared pitch page is served by the existing Render service at `/pitch/`. Its editable source is `pitch/content.json`.

## Team editing

1. Open the GitHub source link from the pitch page.
2. Edit `pitch/content.json` on a new branch.
3. Keep challenge statements, product claims, role assignments, and results factual and team-confirmed.
4. Open a pull request for review. Merging to `main` updates the Render deployment.

The page's local editing mode and standalone HTML export are useful for drafting and presenting. They do not write back to GitHub or share local drafts with teammates. Use a pull request to update the shared version.

## Current URLs

- Team story and pitch: `https://hackathon-2026-api.onrender.com/pitch/`
- Product preview: `https://hackathon-2026-api.onrender.com/`
- Repository: `https://github.com/Pemonition/Hackaton-2026`
- Jira project board: `https://reghash.atlassian.net/jira/software/projects/SIGX/boards/34`

The URLs above are the planned shared routes. Verify `/pitch/` after the next Render deployment before presenting it as live.
