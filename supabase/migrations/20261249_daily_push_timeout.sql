-- Daily messages stopped arriving: each call to the push function was cut
-- after pg_net's default 5 s, before Firebase had sent every message.
-- Calls now wait up to 60 s and carry 50 students each.
create or replace function public.epsilon_daily_push(
  which text,
  is_manual boolean default false
) returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  secret text;
  base text;
  s public.daily_push_settings;
  m public.daily_push_messages;
  ids text[];
  chunk text[];
  personal text;
  t_title text;
  t_body text;
  i integer;
  total integer := 0;
begin
  if which not in ('morning', 'evening') then
    raise exception 'slot must be morning or evening';
  end if;
  if is_manual and exists (
    select 1 from public.daily_push_log l
    where l.manual and l.sent_at > now() - interval '10 minutes'
  ) then
    raise exception 'انتظر 10 دقائق بين كل إرسال يدوي';
  end if;

  select value into secret from public.push_config where key = 'push_secret';
  select value into base from public.push_config where key = 'supabase_url';
  if secret is null or base is null then
    raise exception 'push_config is missing push_secret or supabase_url';
  end if;
  select value into personal from public.push_config where key = 'personal_names';
  select * into s from public.daily_push_settings where id = 1;

  -- The least-sent active message of this slot (ties broken at random), so
  -- every message goes out before any repeats.
  select * into m from public.daily_push_messages
  where active and slot in (which, 'any')
  order by sent_count, coalesce(last_sent_at, 'epoch'), random()
  limit 1;
  if m.id is null then
    return 0;
  end if;

  select array_agg(u.id::text) into ids
  from public.users u
  where coalesce(u.push_token, '') <> ''
    and coalesce(u.status, 'active') not in ('blocked', 'frozen', 'rejected')
    and (
      coalesce(s.audience, 'students') = 'everyone'
      or (u.role = 'student' and (
        coalesce(s.audience, 'students') = 'students'
        or exists (
          select 1 from public.subject_subscriptions x
          where x.student_id = u.id and x.status = 'active'
            and (x.expires_at is null or x.expires_at > now())
        )
      ))
    );
  ids := coalesce(ids, '{}');
  t_title := m.title;
  t_body := m.body;
  if coalesce(personal, '') <> 'on' then
    t_title := replace(t_title, '{name}', 'بطل');
    t_body := replace(t_body, '{name}', 'بطل');
  end if;

  -- 50 students per call, so each call finishes quickly.
  i := 1;
  while i <= coalesce(array_length(ids, 1), 0) loop
    chunk := ids[i : i + 49];
    perform net.http_post(
      url := base || '/functions/v1/push',
      headers := jsonb_build_object(
        'content-type', 'application/json',
        'x-push-secret', secret
      ),
      body := jsonb_build_object(
        'user_ids', to_jsonb(chunk),
        'title', t_title,
        'body', t_body,
        'data', jsonb_build_object('type', 'daily', 'slot', which)
      ),
      -- The default 5 s was too short once there were many students: the
      -- call was cut before Firebase had sent every message.
      timeout_milliseconds := 60000
    );
    total := total + array_length(chunk, 1);
    i := i + 50;
  end loop;

  update public.daily_push_messages
    set sent_count = sent_count + 1, last_sent_at = now()
    where id = m.id;
  insert into public.daily_push_log (slot, message_id, title, recipients, manual)
    values (which, m.id, m.title, total, is_manual);
  if not is_manual then
    if which = 'morning' then
      update public.daily_push_settings set last_morning = current_date where id = 1;
    else
      update public.daily_push_settings set last_evening = current_date where id = 1;
    end if;
  end if;
  return total;
end;
$$;
grant execute on function public.epsilon_daily_push(text, boolean) to anon, authenticated;
