#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
export BASE_URL="${1:-}"
BASE_URL="${BASE_URL%/}"
export RPS=${2:-1} DURATION=${3:-1m}
if [[ ! "$BASE_URL" =~ ^https://[A-Za-z0-9.-]+$ || ! "$RPS" =~ ^([1-9]|10)$ || ! "$DURATION" =~ ^(30s|1m|3m)$ ]]; then
  echo "테스트 허용된 개발용 HTTPS 주소와 1~10 RPS, 30s/1m/3m 중 하나를 지정하세요."; exit 1
fi
export K6_PROMETHEUS_RW_SERVER_URL=http://127.0.0.1:19090/api/v1/write
export K6_PROMETHEUS_RW_TREND_STATS='p(95),p(99),avg'
export K6_PROMETHEUS_RW_STALE_MARKERS=true
curl -fsS --noproxy '*' --max-time 5 http://127.0.0.1:19090/api/v1/status/flags |
  jq -e '.data["web.enable-remote-write-receiver"] | tostring == "true"' >/dev/null ||
  { echo 'Prometheus 포트 포워딩과 Remote Write 수신 설정을 확인하세요.'; exit 1; }
read -rs -p "$BASE_URL 개발용 테스트 계정의 액세스 토큰 입력 (Bearer 제외): " ACCESS_TOKEN
echo
[[ -n "$ACCESS_TOKEN" && "$ACCESS_TOKEN" =~ ^[a-zA-Z0-9_.-]+$ ]] || exit 1
export ACCESS_TOKEN
EXPECTED_TOTAL=$(printf 'Authorization: Bearer %s\n' "$ACCESS_TOKEN" |
  curl -fsS --max-time 15 -H @- "$BASE_URL/api/v1/inventory/stocks?page=0&size=20" |
  jq -er 'select(.page == 0 and .totalElements > 0 and (.content|length)>0) | .totalElements') ||
  { echo '토큰 또는 재고 시드를 확인하세요.'; exit 1; }
export EXPECTED_TOTAL
id="inventory-$(date +%Y%m%d-%H%M%S)"
echo "$id, $EXPECTED_TOTAL rows, $RPS RPS, $DURATION"
k6 run --quiet --system-tags=name,scenario --tag "testid=$id" -o experimental-prometheus-rw stock-list.js
