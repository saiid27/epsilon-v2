-- The nightly timetable reminder (21:00 Mauritania time) also sends a push
-- notification to each student's phone, not only the in-app notification.
-- Needs supabase/migrations/20261230_admin_request_push.sql (push_config table).

create or replace function public.epsilon_notify_timetable_tomorrow()
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  tomorrow_dow int := extract(dow from (now() at time zone 'Africa/Nouakchott') + interval '1 day')::int;
  added int;
  ids text[];
  secret text;
  base text;
begin
  with day_classes as (
    select t.student_id,
           string_agg(
             to_char(t.starts_at, 'HH24:MI') || '  ' || t.subject_name
               || case when t.room <> '' then ' (' || t.room || ')' else '' end,
             '  •  ' order by t.starts_at
           ) as lines,
           count(*) as n
    from public.student_timetable t
    join public.users u on u.id = t.student_id and u.status = 'active'
    where t.weekday = tomorrow_dow
    group by t.student_id
  ),
  notes as (
    insert into public.notifications(user_id, kind, title, body)
    select d.student_id, 'timetable',
           'حصصك غداً (' || d.n || ')',
           d.lines
    from day_classes d
    where not exists (
      select 1 from public.notifications n
      where n.user_id = d.student_id
        and n.kind = 'timetable'
        and n.created_at > now() - interval '18 hours'
    )
    returning user_id
  )
  select coalesce(array_agg(user_id::text), '{}') into ids from notes;

  added := coalesce(array_length(ids, 1), 0);

  if added > 0 then
    -- Phone notification too. A failure here never stops the in-app reminders.
    begin
      select value into secret from public.push_config where key = 'push_secret';
      select value into base from public.push_config where key = 'supabase_url';
      if secret is not null and base is not null then
        perform net.http_post(
          url := base || '/functions/v1/push',
          headers := jsonb_build_object(
            'content-type', 'application/json',
            'x-push-secret', secret
          ),
          body := jsonb_build_object(
            'user_ids', to_jsonb(ids),
            'title', 'تذكير بحصص الغد',
            'body', 'لديك حصص غداً، اطّلع على جدولك في التطبيق'
          )
        );
      end if;
    exception when others then
      null;
    end;
  end if;

  return added;
end;
$$;
