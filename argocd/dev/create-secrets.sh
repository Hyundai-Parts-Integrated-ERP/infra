#!/usr/bin/env bash
set -eou pipefail

secrets_dir=${1:?사용법: bash create-secrets.sh <환경변수 파일 디렉터리>}

for service in user item inventory procurement sales notification; do
  kubectl -n allright-dev create secret generic "server-${service}-secrets" \
  --from-env-file="${secrets_dir}/server-${service}-secrets.env" \
  --dry-run=client -o yaml |
  kubectl -n allright-dev apply --server-side -f -
done
