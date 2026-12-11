-- A new subscription request also appears in the admins' in-app notifications
-- list (not only as a phone push). Replaces the trigger function from
-- 20261230_admin_request_push.sql; the triggers on the three request tables
-- stay as they are.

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
  -- 1) In-app notification for every admin. Never blocks the student's request.
  begin
    select name into who from public.users where id = new.student_id;

    insert into public.notifications(user_id, kind, title, body)
    select u.id, 'admin_request', 'طلب اشتراك جديد',
           coalesce(who, 'طالب') || ' قدّم طلب اشتراك، راجعه في لوحة الإدارة'
    from public.users u
    where u.role = 'admin';
  exception when others then
    null;
  end;

  -- 2) Phone push to admins who have a device token.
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
    -- A failed push must never block the student's request.
    null;
  end;
  return new;
end;
$$;
