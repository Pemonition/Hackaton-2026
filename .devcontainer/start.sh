#!/usr/bin/env bash
# Builds or starts the SignalX Compose stack inside GitHub Codespaces.
set -euo pipefail
cd "$(dirname "$0")/.."

# In a codespace the panel is served at https://<codespace>-8080.<forwarding domain>, not localhost.
if [[ -n "${CODESPACE_NAME:-}" && -z "${API_BASE_URL:-}" ]]; then
  export API_BASE_URL="https://${CODESPACE_NAME}-8080.${GITHUB_CODESPACES_PORT_FORWARDING_DOMAIN:-app.github.dev}"
fi

for _ in $(seq 1 30); do docker info >/dev/null 2>&1 && break; sleep 2; done

case "${1:-up}" in
  build) docker compose build ;;
  up) docker compose up -d && echo "SignalX starting: open the Ports tab → 8080 (panel). Logs: docker compose logs -f api" ;;
  *) echo "usage: $0 build|up" >&2; exit 2 ;;
esac
