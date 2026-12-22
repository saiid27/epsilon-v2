-- Daily messages stopped arriving: each call to the push function was cut
-- after pg_net's default 5 s, before Firebase had sent every message.
-- Calls now wait up to 60 s and carry 50 students each. Written without
-- "select ... into" so the Supabase SQL editor does not split it.
create or replace function public.epsilon_daily_push(
  which text,
  is_manual boolean default false
) returns integer
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_secret text;
  v_base text;
  v_personal text;
  v_settings public.daily_push_settings;
  v_msg public.daily_push_messages;
  v_ids text[];
  v_chunk text[];
  v_title text;
  v_body text;
  v_i integer;
  v_total integer := 0;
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

  v_secret := (select c.value from public.push_config c where c.key = 'push_secret');
  v_base := (select c.value from public.push_config c where c.key = 'supabase_url');
  if v_secret is null or v_base is null then
    raise exception 'push_config is missing push_secret or supabase_url';
  end if;
  v_personal := (select c.value from public.push_config c where c.key = 'personal_names');
  v_settings := (select t from public.daily_push_settings t where t.id = 1);

  v_msg := (
    select t from public.daily_push_messages t
    where t.active and t.slot in (which, 'any')
    order by t.sent_count, coalesce(t.last_sent_at, 'epoch'), random()
    limit 1
  );
  if v_msg.id is null then
    return 0;
  end if;

  v_ids := (
    select array_agg(u.id::text)
    from public.users u
    where coalesce(u.push_token, '') <> ''
      and coalesce(u.status, 'active') not in ('blocked', 'frozen', 'rejected')
      and (
        coalesce(v_settings.audience, 'students') = 'everyone'
        or (u.role = 'student' and (
          coalesce(v_settings.audience, 'students') = 'students'
          or exists (
            select 1 from public.subject_subscriptions x
            where x.student_id = u.id and x.status = 'active'
              and (x.expires_at is null or x.expires_at > now())
          )
        ))
      )
  );
  v_ids := coalesce(v_ids, '{}');
  v_title := v_msg.title;
  v_body := v_msg.body;
  if coalesce(v_personal, '') <> 'on' then
    v_title := replace(v_title, '{name}', 'بطل');
    v_body := replace(v_body, '{name}', 'بطل');
  end if;

  v_i := 1;
  while v_i <= coalesce(array_length(v_ids, 1), 0) loop
    v_chunk := v_ids[v_i : v_i + 49];
    perform net.http_post(
      url := v_base || '/functions/v1/push',
      headers := jsonb_build_object('content-type', 'application/json', 'x-push-secret', v_secret),
      body := jsonb_build_object(
        'user_ids', to_jsonb(v_chunk),
        'title', v_title,
        'body', v_body,
        'data', jsonb_build_object('type', 'daily', 'slot', which)
      ),
      timeout_milliseconds := 60000
    );
    v_total := v_total + array_length(v_chunk, 1);
    v_i := v_i + 50;
  end loop;

  update public.daily_push_messages
    set sent_count = sent_count + 1, last_sent_at = now()
    where id = v_msg.id;
  insert into public.daily_push_log (slot, message_id, title, recipients, manual)
    values (which, v_msg.id, v_msg.title, v_total, is_manual);
  if not is_manual then
    if which = 'morning' then
      update public.daily_push_settings set last_morning = current_date where id = 1;
    else
      update public.daily_push_settings set last_evening = current_date where id = 1;
    end if;
  end if;
  return v_total;
end;
$fn$;

grant execute on function public.epsilon_daily_push(text, boolean) to anon, authenticated;
