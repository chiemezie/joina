#!/usr/bin/env bash
# T066: two accepts at the same moment cannot exceed the seats.
# Needs a throwaway database with the stub, migration and seed applied.
# Usage: DB=joina_t2 bash supabase/tests/seat_race_test.sh   (PGHOST/PGPORT/PGUSER from the environment)
set -euo pipefail
DB=${DB:?set DB to a throwaway database}
psql -q -d "$DB" -v ON_ERROR_STOP=1 <<'SQL'
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000a1', 'poster@race.test', '{"full_name":"Race Poster"}'),
 ('00000000-0000-0000-0000-0000000000b1', 'one@race.test', '{"full_name":"Race One"}'),
 ('00000000-0000-0000-0000-0000000000b2', 'two@race.test', '{"full_name":"Race Two"}');
update public.profiles set date_of_birth = '1990-01-01', gender = 'male' where email like '%@race.test';
update public.profiles set status = 'email_verified' where email like '%@race.test';
update public.profiles set status = 'phone_verified' where email like '%@race.test';
update public.profiles set status = 'pending_review' where email like '%@race.test';
update public.profiles set status = 'photo_approved' where email like '%@race.test';
update public.profiles set status = 'nin_submitted' where email like '%@race.test';
update public.profiles set status = 'verified' where email like '%@race.test';
insert into public.journeys (id, poster_id, direction, airport_id, area_id, departs_at, seats_total)
values ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000a1', 'to_airport',
        (select id from public.airports where code = 'ABV'), (select id from public.areas where name = 'Kubwa'),
        now() + interval '1 day', 2);
insert into public.journey_requests (id, journey_id, requester_id, seats) values
 ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1', 2),
 ('00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b2', 2);
SQL
accept() {
  psql -d "$DB" -X -q <<SQL 2>&1
begin;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000a1', true);
set local role authenticated;
select public.respond_to_request('$1', true);
select pg_sleep(2);
commit;
SQL
}
accept 00000000-0000-0000-0000-0000000000d1 > /tmp/race_a.txt &
accept 00000000-0000-0000-0000-0000000000d2 > /tmp/race_b.txt &
wait
taken=$(psql -d "$DB" -Atc "select seats_taken from public.journeys where id = '00000000-0000-0000-0000-0000000000c1'")
accepted=$(psql -d "$DB" -Atc "select count(*) from public.journey_requests where journey_id = '00000000-0000-0000-0000-0000000000c1' and status = 'accepted'")
psql -q -d "$DB" -c "delete from auth.users where email like '%@race.test'"
if [ "$taken" = "2" ] && [ "$accepted" = "1" ] && grep -q not_enough_seats /tmp/race_a.txt /tmp/race_b.txt; then
  echo "pass: two accepts at the same moment, one wins, seats_taken=$taken"
else
  echo "FAILED: seats_taken=$taken accepted=$accepted"; cat /tmp/race_a.txt /tmp/race_b.txt; exit 1
fi
