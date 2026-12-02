#!/usr/bin/env bash
set -eou pipefail

tags_file=$(mktemp)
trap 'rm -f "$tags_file"' EXIT

for service in gateway user item inventory procurement sales notification; do
  file="helm/server-${service}/values-dev.yaml"
  tag=$(sed -nE 's/^  tag:[[:space:]]*"([a-f0-9]+-[0-9]+)"[[:space:]]*$/\1/p' "$file")

  if [[ ! "$tag" =~ ^[a-f0-9]+-[0-9]+$ ]]; then
    printf '이미지 태그 확인 필요: %s\n' "$file" >&2
    exit 1
  fi

  key=$(printf '%s' "$service" | tr '[:lower:]' '[:upper:]')
  printf '%s_IMAGE_TAG=%s\n' "$key" "$tag" >> "$tags_file"
done

docker compose \
  --env-file deploy/ec2/.env \
  --env-file "$tags_file" \
  -f deploy/ec2/compose.yaml "$@"