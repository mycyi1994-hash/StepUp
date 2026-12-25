#!/usr/bin/env bash
# 운영 DB 에 아직 올리지 않은 마이그레이션만 올린다(deploy-sql.yml 이 부른다).
#
# 예전에는 main 에 합칠 때마다 setup.sql 전체(마이그레이션 150개 · 330만 자)를 한 트랜잭션으로 다시 올렸다.
# 그동안 신발 · 크루 같은 표가 잠겨 앱 요청이 시간 한도를 넘겼다 — 2026-12-25 0시 06분 ~ 28분, 고객 문의
# "강화가 금방 또 안 된다". 이제는 올린 마이그레이션을 economy.schema_migrations 에 적고, 없는 것만
# 하나씩(파일 하나 = 트랜잭션 하나) 올린다. 잠금은 3초만 기다리고 못 얻으면 잠시 뒤 다시.
#
#   SUPABASE_DB_URL=… scripts/deploy-migrations.sh          # 새 마이그레이션만
#   SUPABASE_DB_URL=… DEPLOY_MODE=full scripts/deploy-migrations.sh   # 예전처럼 setup.sql 전체(손으로만)
#
# 처음 돌 때(표가 비어 있으면) 0150 까지는 이미 올라가 있는 것으로 적는다 — 운영 DB 는 2026-12-25 배포
# (30684844 · setup.sql 전체)로 0150 까지 올라가 있다. 새 DB 에 처음 설치할 때는 DEPLOY_MODE=full.
#
# 이미 올린 파일을 고치면 운영 DB 에는 다시 올리지 않고 빨갛게 알린다 — 고칠 것은 새 번호의 파일로 낸다.
# 연결 문자열은 로그에 찍지 않는다(비밀번호가 들어 있다).
set -euo pipefail

: "${SUPABASE_DB_URL:?SUPABASE_DB_URL 이 없습니다}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIR="${MIGRATIONS_DIR:-$ROOT/supabase/migrations}"
SETUP="${SETUP_SQL:-$ROOT/supabase/setup.sql}"
MODE="${DEPLOY_MODE:-new}"
BASELINE="${DEPLOY_BASELINE:-0150}"
TRIES="${DEPLOY_TRIES:-6}"
WAIT="${DEPLOY_WAIT:-20}"
LOCK="${DEPLOY_LOCK_TIMEOUT:-3s}"
ERR="$(mktemp)"
trap 'rm -f "$ERR"' EXIT

say() { echo "$*"; [ -n "${GITHUB_STEP_SUMMARY:-}" ] && echo "$*" >>"$GITHUB_STEP_SUMMARY" || true; }
db() { PGCONNECT_TIMEOUT=20 psql "$SUPABASE_DB_URL" -X -v ON_ERROR_STOP=1 -q "$@"; }

# 잠금 대기 · 연결 문제만 다시 올린다. SQL 오류는 몇 번을 올려도 같다
retryable() {
  grep -qiE 'lock timeout|canceling statement due to lock|deadlock detected|could not connect|connection to server|server closed the connection|terminating connection|SSL SYSCALL|timeout expired|Connection refused|Connection reset|could not translate host' "$ERR"
}

# DETAIL(행 내용 · 키 값)만 빼고 오류 · 위치는 남긴다(마이그레이션은 공개다). 괄호 안 값은 가린다
show_err() { grep -v -E '^DETAIL:' "$ERR" | sed -E '/(ERROR|FATAL):/ s/\([^)]*\)/(…)/g' | head -20 >&2 || true; }

# 이름 · 내용 해시를 SQL 값 목록으로(파일 이름은 숫자 · 영문 · _ 만 — 아래에서 확인한다)
values_of() {
  local f first=1
  for f in "$@"; do
    [ $first = 1 ] || printf ','
    first=0
    printf "('%s','%s')" "$(basename "$f")" "$(sha256sum "$f" | cut -d' ' -f1)"
  done
}

with_retry() { # 이름, psql 인자…
  local label=$1 attempt
  shift
  for attempt in $(seq 1 "$TRIES"); do
    if db "$@" 2>"$ERR"; then return 0; fi
    show_err
    if ! retryable; then
      echo "::error::$label — SQL 오류라 다시 올리지 않습니다(위 psql 오류)."
      return 1
    fi
    if [ "$attempt" -lt "$TRIES" ]; then
      echo "::warning::$label — 잠금 대기 · 연결 문제 ($attempt/$TRIES), ${WAIT}초 뒤 다시."
      sleep "$WAIT"
    fi
  done
  echo "::error::$label — $TRIES 번 모두 올리지 못했습니다."
  return 1
}

mapfile -t FILES < <(find "$DIR" -maxdepth 1 -name '*.sql' -printf '%f\n' | LC_ALL=C sort)
[ "${#FILES[@]}" -gt 0 ] || { echo "::error::마이그레이션 파일이 없습니다"; exit 1; }
for f in "${FILES[@]}"; do
  [[ "$f" =~ ^[0-9]{4}_[A-Za-z0-9_]+\.sql$ ]] || { echo "::error::파일 이름이 규칙(0000_이름.sql)에 맞지 않습니다: $f"; exit 1; }
done
PATHS=("${FILES[@]/#/$DIR/}")

TRACK="create schema if not exists economy;
create table if not exists economy.schema_migrations (
  name text primary key,
  sha256 text not null,
  applied_at timestamptz not null default now());
revoke all on table economy.schema_migrations from public;
do \$\$ begin
  if exists (select 1 from pg_roles where rolname = 'anon') then revoke all on table economy.schema_migrations from anon; end if;
  if exists (select 1 from pg_roles where rolname = 'authenticated') then revoke all on table economy.schema_migrations from authenticated; end if;
end \$\$;"

if [ "$MODE" = "full" ]; then
  say "setup.sql 전체를 올립니다(DEPLOY_MODE=full)."
  with_retry "setup.sql" -f "$SETUP"
  with_retry "올린 기록" -1 -c "$TRACK" -c "insert into economy.schema_migrations (name, sha256) values $(values_of "${PATHS[@]}")
    on conflict (name) do update set sha256 = excluded.sha256, applied_at = now();"
  say "적용했습니다: setup.sql 전체 · 마이그레이션 ${#FILES[@]}개를 올린 것으로 적었습니다."
  exit 0
fi
[ "$MODE" = "new" ] || { echo "::error::DEPLOY_MODE 는 new 또는 full 입니다"; exit 1; }

# 기록 표가 없거나 비어 있으면 — 기준 번호까지는 올라가 있는 것으로 적는다(한 번만)
BASE=()
for i in "${!FILES[@]}"; do
  [[ "${FILES[$i]:0:4}" > "$BASELINE" ]] || BASE+=("${PATHS[$i]}")
done
SEED="select 1;"
if [ "${#BASE[@]}" -gt 0 ]; then
  SEED="insert into economy.schema_migrations (name, sha256)
  select v.name, v.sha256 from (values $(values_of "${BASE[@]}")) v (name, sha256)
   where not exists (select 1 from economy.schema_migrations);"
fi
with_retry "기록 표" -1 -c "$TRACK" -c "$SEED"

ROWS="$(db -At -F '|' -c "select name, sha256 from economy.schema_migrations" 2>"$ERR")" || { show_err; exit 1; }
declare -A DONE=()
while IFS='|' read -r name sha; do
  [ -n "$name" ] && DONE["$name"]="$sha"
done <<<"$ROWS"

PENDING=()
CHANGED=()
for i in "${!FILES[@]}"; do
  name="${FILES[$i]}"
  if [ -z "${DONE[$name]+x}" ]; then
    PENDING+=("${PATHS[$i]}")
  elif [ "${DONE[$name]}" != "$(sha256sum "${PATHS[$i]}" | cut -d' ' -f1)" ]; then
    CHANGED+=("$name")
  fi
done

if [ "${#PENDING[@]}" -eq 0 ]; then
  say "새 마이그레이션이 없습니다(운영 DB 에 올린 것 ${#DONE[@]}개)."
fi
for path in "${PENDING[@]}"; do
  name="$(basename "$path")"
  with_retry "$name" -1 \
    -c "set local lock_timeout = '$LOCK'; set local client_min_messages = warning;" \
    -f "$path" \
    -c "insert into economy.schema_migrations (name, sha256) values $(values_of "$path"); notify pgrst, 'reload schema';"
  say "적용했습니다: $name"
done

if [ "${#CHANGED[@]}" -gt 0 ]; then
  for name in "${CHANGED[@]}"; do
    echo "::error::$name — 운영 DB 에 올린 뒤 내용이 바뀌었습니다. 다시 올리지 않았습니다. 고칠 것은 새 번호의 마이그레이션으로 내세요."
  done
  say "올린 뒤 바뀐 파일: ${CHANGED[*]} — 운영 DB 에는 그대로입니다."
  exit 1
fi
