# EKS 재고 조회 부하 테스트

개발 EKS의 Gateway를 통해 재고 목록을 조회하고 Grafana에서 k6, Pod, JVM, DB 연결 풀 지표를 함께 본다. 아래 명령은 `infra` 루트에서 실행한다. 로컬 도구는 k6 2.4, jq, curl, kubectl을 사용한다.

## 배포 순서

1. `server-inventory`에서 Actuator와 Micrometer Prometheus 레지스트리가 포함된 이미지를 먼저 빌드한다. 개발용 이미지 태그가 해당 버전으로 갱신됐는지 확인한다.
2. `helm/server-inventory`의 변경 사항을 개발 환경에 반영한다. Argo CD의 `server-inventory-dev`가 Synced, Healthy인지 확인한다. 개발 값에서만 `monitoring.enabled`가 켜지며 ClusterIP의 기존 http 포트에서 `/actuator/prometheus`를 노출한다. Gateway나 ALB에 해당 경로를 추가할 필요가 없다.
3. `monitoring` 네임스페이스의 Prometheus는 `release: monitoring` 라벨이 붙은 ServiceMonitor를 선택한다. ServiceMonitor는 같은 네임스페이스의 Inventory Service 라벨을 기준으로 15초마다 수집한다. Prometheus의 Remote Write 수신은 `argocd/platform/monitoring.yaml`에 설정되어 있다.

```bash
kubectl config current-context
kubectl -n allright-dev rollout status deployment/server-inventory
kubectl -n allright-dev get svc,servicemonitor server-inventory --show-labels
kubectl -n monitoring get prometheus -o custom-columns='NAME:.metadata.name,RW:.spec.enableRemoteWriteReceiver'
```

## Grafana와 Prometheus 연결

개발 클러스터인지 확인한 뒤 두 터미널에서 각각 실행한다. 수신 API를 인터넷에 공개하지 않는다.

```bash
kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 19090:9090
```

한두 번 수집한 뒤 다음 명령으로 수집 대상과 지표를 확인한다. 첫 결과에서 모든 Pod가 1이고 두 번째 결과에서 각 지표가 한 개 이상이어야 한다.

```bash
curl -fsSG http://127.0.0.1:19090/api/v1/query --data-urlencode 'query=up{namespace="allright-dev",service="server-inventory"}' | jq '.data.result[] | [.metric.pod,.value[1]]'
curl -fsSG http://127.0.0.1:19090/api/v1/query --data-urlencode 'query=count by (__name__) ({namespace="allright-dev",service="server-inventory",__name__=~"jvm_memory_used_bytes|jvm_gc_overhead|hikaricp_connections_active"})' | jq '.data.result'
```

결과가 비면 ServiceMonitor의 release 라벨, Service 메타데이터 라벨과 포트 이름을 확인한다. 값이 0이면 Prometheus Targets에서 HTTP 오류와 배포 이미지, 노출 설정을 확인한다.

[Grafana](http://localhost:3000)의 Dashboards → New → Import에서 [inventory.json](inventory.json)을 선택하고 Prometheus 데이터 소스를 지정한다. 기존 6개 패널 버전을 가져온 적이 있다면 업데이트된 12개 패널 버전으로 다시 가져온다. Grafana 영속화가 꺼져 있으므로 JSON을 Git에서 관리한다.

## 재고 조회 실행

공유 개발 환경의 부하 테스트 가능 시간과 전용 계정을 확인한다. 아래 명령이 요청하는 토큰에는 개발 계정의 accessToken 값만 입력한다. 로컬용 scale.sh를 개발 RDS에 사용하지 않는다.

```bash
bash k6/eks/run-eks.sh https://api.allright-erp.com 1 3m
```

- Grafana에서 최근 15분을 선택한다. k6 패널은 실행 ID별로 구분한다. 서버 패널에는 같은 시간대의 다른 사용자 요청이 포함된다. 응답 시간은 k6의 p95·p99와 서버의 1분 평균을 구분해 해석한다.
- 재고 목록의 HTTP 지표는 첫 요청 이후부터 생긴다. 누락 반복이 없으면 해당 패널에 시계열이 없을 수 있다. 공유 DB의 총 재고 수가 달라지면 응답 검사가 실패한다.
- 응답 지연과 함께 힙 사용량, GC 시간 비율, HikariCP 대기 스레드와 연결 획득 시간이 변하는지 확인한다. 이 지표는 RDS 자체의 CPU나 쿼리 실행 시간을 측정하지 않는다.
- 실행이 끝나면 포워딩을 Ctrl+C로 종료한다. k6 2.4의 experimental-prometheus-rw 출력은 v3에서 제거 예정이므로 업그레이드 전에 OpenTelemetry 출력과 대시보드 쿼리를 함께 검토한다.
