#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../local"
docker compose --env-file .env -p allright-k6 -f docker-compose.yaml -f ../k6/compose.k6.yaml "$@"
