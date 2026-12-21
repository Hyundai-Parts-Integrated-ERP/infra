# AllRight 재고 목록 부하 테스트

모든 명령은 infra 저장소 루트에서 실행한다. Docker Desktop이 실행 중이어야 하며 Docker Compose 2.24.4 이상과 k6, jq, curl이 필요하다. local/.env가 없다면 local/.env.example을 복사하고 테스트용 설정을 채운다. 기존 .env를 덮어쓰지 않는다.

## 1. 테스트 스택 실행

```bash
bash k6/stack.sh config --quiet
bash k6/stack.sh up -d --build server-gateway
bash k6/stack.sh ps
bash k6/stack.sh logs --tail 30 server-user server-inventory server-gateway
curl -fsS http://127.0.0.1:18080/actuator/health
```

allright-k6 프로젝트의 별도 볼륨을 사용한다. Gateway, User, Inventory, PostgreSQL, Redis만 시작한다. Gateway의 health가 UP이어도 다른 서비스의 시드 작업이 끝나지 않았을 수 있다. Inventory에 docker,local 프로필을 켜며, 재고 테이블이 비어 있을 때만 초기 데이터가 들어간다.

## 2. 첫 실행

```bash
bash k6/run.sh HQ001 1 30s
bash k6/run.sh BR001 1 30s
```

비밀번호는 server-user의 UserSeedRunner.java에 설정된 로컬 시드 값을 입력한다. 실행마다 로그인 1회와 조회 1회로 사전 확인 후 측정한다. 토큰을 결과 파일에 쓰지 않는다. 기본 토큰 수명 30분 이내로 실행한다. 사용자 1명의 토큰을 가상 사용자가 공유하므로 계정별 로그인 부하를 측정하지 않는다.

최초 시드 기준 HQ001은 801건 중 첫 20건, BR001은 9건 중 9건이 예상된다. 빈 결과면 측정을 시작하지 않는다. 조회 도중 총 건수가 바뀌면 검사에 실패한다.

## 3. 기준 측정

```bash
bash k6/run.sh HQ001 5 1m
bash k6/run.sh HQ001 10 3m
bash k6/run.sh BR001 10 3m
```

첫 1분은 워밍업으로 제외한다. 결과는 k6/results/에 저장한다. 같은 데이터와 계정, RPS, 실행 시간으로 3회 반복해 p95의 중앙값을 기록한다. 별도 터미널에서 docker stats로 CPU와 메모리를 관찰한다. 기준은 잠정값이다. p95 500ms 미만, p99 1초 미만, HTTP 실패율 1% 미만, 응답 검사 성공률 99% 초과, 누락 반복 0건을 확인한다. 기준 미달이면 원인을 확인한 뒤 부하를 높인다. dropped_iterations 발생 시 가상 사용자 수와 부하 발생기 자원도 함께 확인한다.

## 4. 선택 사항으로 재고 건수 확대

테스트 전용 DB에만 합성 행을 추가한다. 초기 801건 측정이 끝난 후 작은 목표부터 진행한다. 명령 인자는 추가량이 아니라 전체 목표 건수다. 기존 행은 삭제하지 않으며 건수를 줄일 수 없다.

```bash
bash k6/scale.sh 1000
bash k6/run.sh HQ001 1 30s
bash k6/run.sh HQ001 5 1m
bash k6/run.sh HQ001 10 3m
```

다음 목표는 10000, 100000 순이다. 각 규모에서 같은 조건을 반복한다. 데이터 규모를 고정한 후 부하를 10, 30, 50 RPS 순으로 높인다. 응답 지연이나 오류가 급증하면 중단한다. 합성 K6- SKU는 모든 창고에 분산되며 부품 스텁에 없는 값이어서 부품명 등이 null이다. 이 실험은 재고 읽기와 메모리 정렬 비용에 초점을 둔다. 실제 Item 서비스 연동이나 운영 용량을 추정하는 실험에는 한계가 있다.

## 5. 종료

```bash
bash k6/stack.sh down
```

테스트 볼륨과 결과는 보존된다. 일반 로컬 개발용 스택과 분리되어 있다.
