-- Limits for the SMS codes, enforced in the database so that parallel calls
-- cannot get around them:
--   * a code accepts a few wrong answers, then a new one must be requested;
--   * each phone number can request only so many codes per hour and per day.
-- Run this BEFORE deploying the otp and reset-password functions.
-- Safe to run more than once, and with the older functions still deployed.

alter table public.otp_codes
  add column if not exists attempts int not null default 0;

-- One row per code requested, kept for a day.
create table if not exists public.otp_requests (
  id bigint generated always as identity primary key,
  phone text not null,
  requested_at timestamptz not null default now()
);
create index if not exists idx_otp_requests_phone
  on public.otp_requests(phone, requested_at desc);
-- No policy: only the Edge Functions (service role) use this table.
alter table public.otp_requests enable row level security;
revoke all on public.otp_requests from anon, authenticated;
grant select, insert, delete on public.otp_requests to service_role;

-- Stores a new code if the phone is within its limits.
-- Returns 'ok', 'wait' (too soon after the last one) or 'limit'.
-- The app's own "resend" countdown is 60 seconds; 50 here leaves room for
-- slow networks.
create or replace function public.epsilon_otp_start(
  p_phone text,
  p_purpose text,
  p_code text
)
returns text
language plpgsql
set search_path = public
as $fn$
declare
  v_last timestamptz;
  v_hour int;
  v_day int;
begin
  -- One request at a time for the same phone.
  perform pg_advisory_xact_lock(hashtextextended('epsilon_otp:' || p_phone, 0));

  delete from public.otp_requests
  where phone = p_phone and requested_at < now() - interval '1 day';

  select max(requested_at),
         count(*) filter (where requested_at > now() - interval '1 hour'),
         count(*)
  into v_last, v_hour, v_day
  from public.otp_requests
  where phone = p_phone;

  if v_last > now() - interval '50 seconds' then return 'wait'; end if;
  if v_hour >= 5 or v_day >= 10 then return 'limit'; end if;

  insert into public.otp_requests(phone) values (p_phone);
  insert into public.otp_codes(phone, purpose, code, attempts, requested_at, expires_at)
  values (p_phone, p_purpose, p_code, 0, now(), now() + interval '10 minutes')
  on conflict (phone) do update
    set purpose = excluded.purpose,
        code = excluded.code,
        attempts = 0,
        requested_at = excluded.requested_at,
        expires_at = excluded.expires_at;
  return 'ok';
end;
$fn$;

-- Checks a code and counts the wrong answers.
-- Returns 'ok', 'invalid' (wrong, expired or missing) or 'locked'.
create or replace function public.epsilon_otp_check(
  p_phone text,
  p_purpose text,
  p_code text
)
returns text
language plpgsql
set search_path = public
as $fn$
declare
  v_otp public.otp_codes%rowtype;
begin
  -- Locked, so that parallel answers are counted one by one.
  select * into v_otp
  from public.otp_codes
  where phone = p_phone and purpose = p_purpose
  for update;

  if not found or v_otp.expires_at < now() then return 'invalid'; end if;
  if v_otp.attempts >= 5 then return 'locked'; end if;
  if v_otp.code is distinct from p_code then
    update public.otp_codes set attempts = attempts + 1 where phone = p_phone;
    return 'invalid';
  end if;
  return 'ok';
end;
$fn$;

-- Only the Edge Functions may call these.
revoke all on function public.epsilon_otp_start(text, text, text)
  from public, anon, authenticated;
revoke all on function public.epsilon_otp_check(text, text, text)
  from public, anon, authenticated;
grant execute on function public.epsilon_otp_start(text, text, text) to service_role;
grant execute on function public.epsilon_otp_check(text, text, text) to service_role;
