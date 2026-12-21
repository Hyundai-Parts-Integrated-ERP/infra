#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
user=${1:-HQ001}
export RPS=${2:-1}
export DURATION=${3:-30s}
base=http://127.0.0.1:18080
for tool in jq curl k6; do command -v "$tool" >/dev/null || { echo "$tool 설치가 필요합니다."; exit 1; }; done
[[ "$user" =~ ^[A-Za-z0-9_-]+$ && "$RPS" =~ ^([1-9][0-9]?|100)$ && "$DURATION" =~ ^[1-9][0-9]*[sm]$ ]] || {
  echo '사용법: bash k6/run.sh HQ001 10 3m (1~100 RPS, 시간 단위 s 또는 m)'; exit 1;
}
read -r -s -p "$user 로컬 테스트 계정 비밀번호: " password
echo
ACCESS_TOKEN=$(printf '%s' "$password" | jq -Rs --arg id "$user" '{employeeNumber:$id,password:.}' |
  curl --noproxy '*' -fsS --max-time 15 "$base/api/v1/user/auth/web/login" -H 'Content-Type: application/json' --data-binary @- |
  jq -er '.accessToken | select(type=="string" and length>0)')
unset password
export ACCESS_TOKEN
export NO_PROXY=127.0.0.1,localhost
export no_proxy="$NO_PROXY"
export EXPECTED_TOTAL=$(printf 'Authorization: Bearer %s\n' "$ACCESS_TOKEN" |
  curl --noproxy '*' -fsS --max-time 15 -H @- "$base/api/v1/inventory/stocks?page=0&size=20" |
  jq -er 'select(.page == 0 and .totalElements > 0 and (.content|length)>0) | .totalElements')
if [[ ! "$EXPECTED_TOTAL" =~ ^[1-9][0-9]*$ ]]; then echo '재고 조회 실패 또는 빈 데이터. 서비스 로그와 재고 시드를 확인하세요.'; exit 1; fi
mkdir -p results
log="results/$(date +%Y%m%d-%H%M%S)-$user-${EXPECTED_TOTAL}rows-${RPS}rps-$DURATION.txt"
echo "계정=$user 재고=$EXPECTED_TOTAL RPS=$RPS 시간=$DURATION 결과=$log" | tee "$log"
k6 run --quiet --no-color scenarios/inventory/stock-list.js 2>&1 | tee -a "$log"
