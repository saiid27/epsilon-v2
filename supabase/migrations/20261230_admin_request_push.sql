-- Sends a push notification to the admins' phones whenever a student submits
-- a subscription request (subject, group or section package).
--
-- The database calls the "push" Edge Function through pg_net. The function
-- checks the shared secret, so it is stored here in a table that only the
-- database owner can read (row level security is on and has no policies).
-- After this migration, run once in the SQL editor (replace the secret value
-- with the same PUSH_SECRET you saved in Supabase secrets):
--
--   insert into public.push_config (key, value) values
--     ('push_secret', 'PUT_PUSH_SECRET_HERE'),
--     ('supabase_url', 'https://ddjxudwegkrukqmolqtm.supabase.co')
--   on conflict (key) do update set value = excluded.value;

create extension if not exists pg_net;

create table if not exists public.push_config (
  key text primary key,
  value text not null
);
alter table public.push_config enable row level security;

create or replace function public.notify_admins_new_request()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  secret text;
  base text;
  ids text[];
  who text;
begin
  begin
    select value into secret from public.push_config where key = 'push_secret';
    select value into base from public.push_config where key = 'supabase_url';
    if secret is null or base is null then
      return new;
    end if;

    select coalesce(array_agg(id::text), '{}') into ids
      from public.users
      where role = 'admin' and push_token <> '';
    if array_length(ids, 1) is null then
      return new;
    end if;

    select name into who from public.users where id = new.student_id;

    perform net.http_post(
      url := base || '/functions/v1/push',
      headers := jsonb_build_object(
        'content-type', 'application/json',
        'x-push-secret', secret
      ),
      body := jsonb_build_object(
        'user_ids', to_jsonb(ids),
        'title', 'طلب اشتراك جديد',
        'body', coalesce(who, 'طالب') || ' قدّم طلب اشتراك، راجعه في لوحة الإدارة'
      )
    );
  exception when others then
    -- A failed notification must never block the student's request.
    null;
  end;
  return new;
end;
$$;

drop trigger if exists trg_notify_admins_subject_request on public.subject_subscriptions;
create trigger trg_notify_admins_subject_request
  after insert on public.subject_subscriptions
  for each row execute function public.notify_admins_new_request();

drop trigger if exists trg_notify_admins_group_request on public.group_subscriptions;
create trigger trg_notify_admins_group_request
  after insert on public.group_subscriptions
  for each row execute function public.notify_admins_new_request();

drop trigger if exists trg_notify_admins_section_request on public.section_feature_subscriptions;
create trigger trg_notify_admins_section_request
  after insert on public.section_feature_subscriptions
  for each row execute function public.notify_admins_new_request();
