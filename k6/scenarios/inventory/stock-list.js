import http from 'k6/http';
import { check } from 'k6';

const total = Number(__ENV.EXPECTED_TOTAL);
const rate = Number(__ENV.RPS);
const token = __ENV.ACCESS_TOKEN;
if (!token || !(total > 0) || !(rate >= 1 && rate <= 100)) {
  throw new Error('infra에서 bash k6/run.sh 로 시작하세요.');
}

export const options = {
  scenarios: {
    stocks: {
      executor: 'constant-arrival-rate',
      rate, timeUnit: '1s', duration: __ENV.DURATION,
      preAllocatedVUs: Math.max(5, rate), maxVUs: Math.max(10, rate * 2),
    },
  },
  summaryTrendStats: ['avg', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],
  thresholds: {
    http_req_failed: ['rate<0.01'],
    checks: ['rate>0.99'],
    http_req_duration: ['p(95)<500', 'p(99)<1000'],
    dropped_iterations: ['count==0'],
  },
};

export default function () {
  const res = http.get('http://127.0.0.1:18080/api/v1/inventory/stocks?page=0&size=20', {
    headers: { Authorization: 'Bearer ' + token },
    redirects: 0, timeout: '10s', tags: { name: 'stocks-page-0' },
  });
  check(res, {
    'valid inventory page': (r) => {
      if (r.status !== 200) return false;
      try {
        const b = r.json();
        return b.page === 0 && b.totalElements === total && Array.isArray(b.content)
          && b.content.length === Math.min(total, 20)
          && b.content.every(row => row.sku && row.warehouseCode);
      } catch { return false; }
    },
  });
}
