#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
case "${1:-}" in
  1000|10000|100000) target=$1 ;;
  *) echo '사용법: bash k6/scale.sh 1000|10000|100000'; exit 1 ;;
esac
bash stack.sh exec -T postgres psql -X -v ON_ERROR_STOP=1 -v target="$target" -U inventory_user -d inventory_db <<'SQL'
BEGIN;
LOCK TABLE stocks IN SHARE ROW EXCLUSIVE MODE;
SELECT count(*) AS before_count FROM stocks \gset
SELECT (:before_count >= 801 AND :before_count <= :target AND EXISTS (SELECT 1 FROM warehouses)) AS ready \gset
\if :ready
WITH wh AS (SELECT array_agg(code ORDER BY code) AS codes FROM warehouses)
INSERT INTO stocks (sku, warehouse_code, current_quantity, reserved_quantity, safety_stock_override, version)
SELECT 'K6-' || lpad(n::text, 6, '0'), codes[1 + ((n - 1) % cardinality(codes))], n % 100, 0, 10, 0
FROM wh CROSS JOIN generate_series(:before_count + 1, :target) AS seq(n);
SELECT count(*) AS total FROM stocks;
COMMIT;
ANALYZE stocks;
\else
ROLLBACK;
\echo '시드가 없거나 기존 행 수가 목표치를 초과했습니다. 데이터를 변경하지 않았습니다.'
DO $$ BEGIN RAISE EXCEPTION 'Invalid seed or target'; END $$;
\endif
SQL
