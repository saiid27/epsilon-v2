-- Notifications reach every installed app, not only signed-in students:
-- the app joins the Firebase topic «all», and the daily messages, the
-- admin's notifications and new announcements are also sent to that topic.

create or replace function public.epsilon_push_all(
  push_title text,
  push_body text,
  push_data jsonb default '{}'::jsonb
) returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_secret text;
  v_base text;
begin
  v_secret := (select c.value from public.push_config c where c.key = 'push_secret');
  v_base := (select c.value from public.push_config c where c.key = 'supabase_url');
  if v_secret is null or v_base is null or coalesce(push_title, '') = '' then
    return;
  end if;
  perform net.http_post(
    url := v_base || '/functions/v1/push',
    headers := jsonb_build_object('content-type', 'application/json', 'x-push-secret', v_secret),
    body := jsonb_build_object(
      'topic', 'all',
      'title', push_title,
      'body', coalesce(push_body, ''),
      'data', coalesce(push_data, '{}'::jsonb)
    ),
    timeout_milliseconds := 60000
  );
exception when others then
  null;
end;
$fn$;

-- One student's phone (approval, rejection, account activated). Same as
-- before, with the 60 s wait.
create or replace function public.epsilon_push_student(
  target uuid,
  push_title text,
  push_body text
) returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_secret text;
  v_base text;
begin
  v_secret := (select c.value from public.push_config c where c.key = 'push_secret');
  v_base := (select c.value from public.push_config c where c.key = 'supabase_url');
  if v_secret is null or v_base is null then
    return;
  end if;
  if not exists (select 1 from public.users u where u.id = target and coalesce(u.push_token, '') <> '') then
    return;
  end if;
  perform net.http_post(
    url := v_base || '/functions/v1/push',
    headers := jsonb_build_object('content-type', 'application/json', 'x-push-secret', v_secret),
    body := jsonb_build_object(
      'user_ids', jsonb_build_array(target::text),
      'title', push_title,
      'body', push_body
    ),
    timeout_milliseconds := 60000
  );
exception when others then
  null;
end;
$fn$;

-- A notification the admin sends to everyone (no user_id) goes to every phone.
create or replace function public.epsilon_after_broadcast_notification()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
begin
  if new.user_id is null then
    perform public.epsilon_push_all(new.title, new.body, jsonb_build_object('type', 'admin'));
  end if;
  return new;
end;
$fn$;
drop trigger if exists trg_epsilon_broadcast_notification on public.notifications;
create trigger trg_epsilon_broadcast_notification
  after insert on public.notifications
  for each row execute function public.epsilon_after_broadcast_notification();

-- A new visible announcement goes to every phone too.
create or replace function public.epsilon_after_announcement()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
begin
  if coalesce(new.active, true) then
    perform public.epsilon_push_all(new.title, new.body, jsonb_build_object('type', 'announcement'));
  end if;
  return new;
end;
$fn$;
drop trigger if exists trg_epsilon_announcement_push on public.announcements;
create trigger trg_epsilon_announcement_push
  after insert on public.announcements
  for each row execute function public.epsilon_after_announcement();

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

  -- Every installed app (signed in or not) through the topic «all»; a phone
  -- that also got it by its own token shows it once (same tag).
  if coalesce(v_settings.audience, 'everyone') <> 'subscribers' then
    perform public.epsilon_push_all(v_title, v_body, jsonb_build_object('type', 'daily', 'slot', which));
  end if;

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
