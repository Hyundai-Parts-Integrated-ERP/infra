#!/usr/bin/env bash
set -euo pipefail

cd /opt/allright/infra
git pull --ff-only origin main

release=$(git log -1 --format=%H -- \
  deploy/ec2 local/postgres/init ':(glob)helm/*/values-dev.yaml')
test -n "$release"

state=/var/lib/allright-deploy/last-successful
if [[ -f "$state" && "$(cat "$state")" == "$release" ]]; then
  exit 0
fi

apps=(
  server-gateway server-user server-item server-inventory
  server-procurement server-sales server-notification
)

echo "Deploying $release"

aws ecr get-login-password --region ap-northeast-2 |
  docker login --username AWS --password-stdin \
    504034151385.dkr.ecr.ap-northeast-2.amazonaws.com

bash deploy/ec2/compose-release.sh pull "${apps[@]}"
bash deploy/ec2/compose-release.sh up -d --no-build --pull never \
  --wait --wait-timeout 180 "${apps[@]}"

printf '%s\n' "$release" > "$state"
echo "Deployed $release"