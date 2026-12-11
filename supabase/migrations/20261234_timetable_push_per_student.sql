-- The nightly timetable push is now personal: each student's phone gets the
-- classes of their own tomorrow, not one generic message.
-- Needs 20261233_approval_push.sql (epsilon_push_student helper).

create or replace function public.epsilon_notify_timetable_tomorrow()
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  tomorrow_dow int := extract(dow from (now() at time zone 'Africa/Nouakchott') + interval '1 day')::int;
  added int := 0;
  rec record;
begin
  for rec in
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
    ins as (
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
      returning user_id, body
    )
    select user_id, body from ins
  loop
    -- One push per student, with that student's own classes.
    perform public.epsilon_push_student(
      rec.user_id,
      'طالبنا المتميز',
      'لديك غداً في الجامعة: ' || rec.body
    );
    added := added + 1;
  end loop;

  return added;
end;
$$;
