#!/usr/bin/env bash
# scripts/deploy-migrations.sh 를 로컬 Postgres 로 두드려 본다(운영 DB 는 건드리지 않는다).
# 작은 가짜 마이그레이션 폴더로: 처음 기록 · 새 것만 · 다시 돌려도 그대로 · 잠금이 풀리면 올림 ·
# SQL 오류에서 멈추고 뒤의 것은 안 올림 · 올린 뒤 바뀐 파일은 빨갛게 · full.
#
#   scripts/test-deploy-migrations.sh
#
# 필요한 것: postgresql 16 (initdb/pg_ctl/psql). 서버는 이 스크립트가 띄운다.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PGBIN="${PGBIN:-/usr/lib/postgresql/16/bin}"
RUNDIR="${RUNDIR:-/var/tmp/stepup-deploytest}"
PORT="${PGPORT:-55450}"
export PATH="$PGBIN:$PATH"

if [ "$(id -u)" = "0" ]; then
  rm -rf "$RUNDIR"
  mkdir -p "$RUNDIR"
  chown -R postgres "$RUNDIR"
  exec su postgres -c "RUNDIR='$RUNDIR' PGPORT='$PORT' PGBIN='$PGBIN' bash '$ROOT/scripts/test-deploy-migrations.sh'"
fi

rm -rf "$RUNDIR/data" "$RUNDIR/m"
mkdir -p "$RUNDIR/m"
initdb -D "$RUNDIR/data" -U postgres --auth=trust >/dev/null
pg_ctl -D "$RUNDIR/data" -l "$RUNDIR/pg.log" -o "-k $RUNDIR -h '' -p $PORT" -w start >/dev/null
trap 'pg_ctl -D "$RUNDIR/data" -m immediate stop >/dev/null 2>&1 || true' EXIT
psql -h "$RUNDIR" -p "$PORT" -U postgres -d postgres -qc "create database t"

export SUPABASE_DB_URL="host=$RUNDIR port=$PORT user=postgres dbname=t"
export MIGRATIONS_DIR="$RUNDIR/m" DEPLOY_WAIT=1 DEPLOY_TRIES=4 DEPLOY_LOCK_TIMEOUT=1s
q() { psql "$SUPABASE_DB_URL" -X -q -At -v ON_ERROR_STOP=1 -c "$1"; }
deploy() { "$ROOT/scripts/deploy-migrations.sh" >"$RUNDIR/out.txt" 2>&1; }
fail() { echo "실패: $1" >&2; cat "$RUNDIR/out.txt" >&2 || true; exit 1; }
ok() { echo "OK $1"; }

# 운영 DB 흉내 — 0001 · 0002 는 이미 올라가 있다(표 하나)
q "create table public.shoes (id int primary key, n int default 0); insert into public.shoes values (1, 0);"
echo "create table if not exists public.shoes (id int primary key, n int default 0);" >"$RUNDIR/m/0001_shoes.sql"
echo "update public.shoes set n = n + 100;" >"$RUNDIR/m/0002_bump.sql"

# 1) 처음 — 기준(0002)까지 적고, 아무것도 다시 돌리지 않는다
DEPLOY_BASELINE=0002 deploy || fail "처음 기록"
[ "$(q 'select count(*) from economy.schema_migrations')" = 2 ] || fail "처음 기록 두 줄"
[ "$(q 'select n from public.shoes')" = 0 ] || fail "기준까지는 다시 돌리지 않는다"
ok "처음엔 기준 번호까지 올린 것으로 적고 다시 돌리지 않는다"

# 2) 새 파일 하나 — 그것만 한 번
echo "update public.shoes set n = n + 1;" >"$RUNDIR/m/0003_one.sql"
DEPLOY_BASELINE=0002 deploy || fail "새 파일"
[ "$(q 'select n from public.shoes')" = 1 ] || fail "새 파일만 한 번"
grep -q "적용했습니다: 0003_one.sql" "$RUNDIR/out.txt" || fail "적용 줄"
ok "새 마이그레이션만 올린다"

# 3) 다시 돌려도 그대로(기준 번호를 바꿔도 표가 차 있으면 기준은 다시 쓰지 않는다)
DEPLOY_BASELINE=0009 deploy || fail "다시"
[ "$(q 'select n from public.shoes')" = 1 ] || fail "두 번 올리지 않는다"
grep -q "새 마이그레이션이 없습니다" "$RUNDIR/out.txt" || fail "없음 줄"
ok "다시 돌려도 같은 것을 두 번 올리지 않는다"

# 4) 표가 잠겨 있으면 기다렸다가, 풀리면 올린다
echo "alter table public.shoes add column if not exists m int;" >"$RUNDIR/m/0004_lock.sql"
psql "$SUPABASE_DB_URL" -X -q -c "begin; lock table public.shoes in access exclusive mode; select pg_sleep(3); commit;" >/dev/null &
LOCKER=$!
sleep 0.5
deploy || fail "잠금 뒤"
wait "$LOCKER"
grep -q "잠금 대기" "$RUNDIR/out.txt" || fail "잠금을 기다렸다"
[ "$(q "select count(*) from information_schema.columns where table_name = 'shoes' and column_name = 'm'")" = 1 ] || fail "잠금이 풀리면 올린다"
ok "잠금은 짧게 기다리고 풀리면 올린다"

# 5) SQL 오류 — 그 파일은 되돌리고 뒤의 것은 올리지 않는다
printf "update public.shoes set n = n + 10;\nselect no_such_function();\n" >"$RUNDIR/m/0005_bad.sql"
echo "update public.shoes set n = n + 1000;" >"$RUNDIR/m/0006_after.sql"
if deploy; then fail "SQL 오류면 실패"; fi
[ "$(q 'select n from public.shoes')" = 1 ] || fail "오류 파일은 통째로 되돌린다 · 뒤 파일 안 올림"
[ "$(q "select count(*) from economy.schema_migrations where name in ('0005_bad.sql', '0006_after.sql')")" = 0 ] || fail "오류 파일 기록 없음"
grep -q "SQL 오류라 다시 올리지 않습니다" "$RUNDIR/out.txt" || fail "오류 줄"
ok "SQL 오류에서 멈추고 아무것도 남기지 않는다"
rm "$RUNDIR/m/0005_bad.sql"
deploy || fail "고친 뒤"
[ "$(q 'select n from public.shoes')" = 1001 ] || fail "오류 파일을 빼면 뒤 파일을 올린다"

# 6) 올린 뒤 바뀐 파일 — 다시 올리지 않고 빨갛게
echo "update public.shoes set n = n + 5;" >"$RUNDIR/m/0003_one.sql"
if deploy; then fail "바뀐 파일이면 실패"; fi
[ "$(q 'select n from public.shoes')" = 1001 ] || fail "바뀐 파일은 다시 올리지 않는다"
grep -q "0003_one.sql — 운영 DB 에 올린 뒤 내용이 바뀌었습니다" "$RUNDIR/out.txt" || fail "바뀜 줄"
ok "올린 뒤 바뀐 파일은 다시 올리지 않고 알린다"

# 7) full — setup.sql 을 올리고 모든 파일을 지금 내용으로 적는다
echo "update public.shoes set n = 0;" >"$RUNDIR/setup.sql"
SETUP_SQL="$RUNDIR/setup.sql" DEPLOY_MODE=full deploy || fail "full"
[ "$(q 'select n from public.shoes')" = 0 ] || fail "full 은 setup.sql 을 올린다"
deploy || fail "full 뒤에는 바뀐 파일이 없다"
grep -q "새 마이그레이션이 없습니다" "$RUNDIR/out.txt" || fail "full 뒤 없음"
ok "full 은 setup.sql 을 올리고 모든 파일을 올린 것으로 적는다"

# 8) 앱 역할은 기록 표를 못 읽는다(운영 DB 에는 anon · authenticated 가 있다)
q "create role anon; create role authenticated; grant usage on schema economy to authenticated;"
SETUP_SQL="$RUNDIR/setup.sql" DEPLOY_MODE=full deploy || fail "역할 뒤 full"
[ "$(q "select has_table_privilege('authenticated', 'economy.schema_migrations', 'select')")" = f ] || fail "앱 역할 읽기 막힘"
ok "앱 역할은 기록 표를 읽지 못한다"

echo "전부 통과했습니다"
