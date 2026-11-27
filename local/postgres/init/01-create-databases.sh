#!/bin/bash
# 서비스별 DB와 계정을 만든다. DB 볼륨이 비어 있을 때 처음 한 번만 실행된다.
set -euo pipefail

SERVICES="auth item inventory procurement sales notification"

for svc in $SERVICES; do
  db="${svc}_db"
  usr="${svc}_user"
  pw_var="${svc^^}_DB_PASSWORD"
  pw="${!pw_var:-}"
  if [ -z "$pw" ]; then
    echo "${pw_var} 환경변수가 없습니다" >&2
    exit 1
  fi

  echo ">> ${db} / ${usr} 생성"
  psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname postgres \
       -v db="$db" -v usr="$usr" -v pw="$pw" <<'EOSQL'
CREATE USER :"usr" WITH PASSWORD :'pw';
CREATE DATABASE :"db" OWNER :"usr";
REVOKE ALL ON DATABASE :"db" FROM PUBLIC;
EOSQL
done

# 서비스 계정이 기본 postgres DB에도 접속하지 못하게 막음
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname postgres \
     -c "REVOKE CONNECT ON DATABASE postgres FROM PUBLIC;"