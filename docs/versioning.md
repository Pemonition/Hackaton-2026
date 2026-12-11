# Versioning and rollback

From 2026-12-11 every release of SignalX that lands on `main` gets an official version number.
The history before that date stays reachable through the `demo-day-2026-12-11` tag and the merged pull requests.

## Numbering

- Versions are `MAJOR.MINOR`: `1.0`, `1.1`, `1.2` … `1.9`, then `2.0`, `2.1` … `2.9`, then `3.0`, and so on.
- Each release that reaches `main` (one pull request or a small group merged together) moves the minor number by one.
- After `x.9` the next release is `(x+1).0`. A major number can also move earlier when the team agrees a change is big
  enough (for example a new database or a breaking API change).
- Git tag: `v1.0`, `v1.1` … (annotated). Every tag has a GitHub Release with its notes and the commit to roll back to.
- [`CHANGELOG.md`](../CHANGELOG.md) is the readable map: version, date, pull requests and the previous version.

## Cutting a release

1. Merge the pull request(s) into `main` (CI green).
2. Add the new section to `CHANGELOG.md` in the same or a follow-up pull request.
3. Tag the resulting `main` commit and publish the release:

   ```sh
   git fetch origin
   git tag -a v1.2 origin/main -m "SignalX v1.2 — <one line>"
   git push origin v1.2
   gh release create v1.2 --title "SignalX v1.2" --notes-file <notes.md>
   ```

Render auto-deploys `main`, so the tagged commit is what the shared preview serves.

## Rolling back

Pick the version to return to in `CHANGELOG.md` (or `git tag -n1`).

- **Fast, production only:** Render → service → *Events* → choose the deploy of the earlier commit → *Rollback*.
  The code on `main` does not change; use it while the fix is prepared.
- **Undo one release on `main`** (keeps history, the normal path): open a pull request that reverts the merge commit
  listed for that version.

  ```sh
  git switch -c revert/v1.1 origin/main
  git revert -m 1 <merge-commit-of-the-release>
  git push -u origin revert/v1.1 && gh pr create --fill
  ```

  The revert is itself a new release (for example `v1.2 — rollback of v1.1`). Never force-push or move an existing tag.
- **See or demo an older version locally:** `git switch --detach v1.0` and `docker compose up --build`.

Database note: releases that add a Flyway migration cannot be undone only by reverting code, because the schema stays
migrated. Such releases are marked "migration" in `CHANGELOG.md` and need a forward fix instead of a revert.
