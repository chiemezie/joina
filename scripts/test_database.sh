#!/usr/bin/env bash
# Applies the migrations to a throwaway Postgres and runs the database tests.
# Locally: PGHOST=... PGPORT=... PGUSER=postgres bash scripts/test_database.sh
set -euo pipefail
cd "$(dirname "$0")/.."
DB=${DB:-joina_ci}
dropdb --if-exists "$DB"
createdb "$DB"
psql -q -d "$DB" -v ON_ERROR_STOP=1 -f supabase/tests/local_supabase_stub.sql
for f in supabase/migrations/*.sql; do
  psql -q -d "$DB" -v ON_ERROR_STOP=1 -f "$f"
done
psql -d "$DB" -v ON_ERROR_STOP=1 -f supabase/tests/database_test.sql 2>&1 | tee /tmp/joina_db_test.txt | grep -E "pass:|FAILED|ERROR" || true
if grep -qE "FAILED|ERROR" /tmp/joina_db_test.txt; then exit 1; fi
echo "$(grep -c 'pass:' /tmp/joina_db_test.txt) database checks passed"
DB="$DB" bash supabase/tests/seat_race_test.sh
