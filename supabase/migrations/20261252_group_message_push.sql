-- When the teacher (or the admin) writes in a group, or announces the
-- session topic, every student who can open the group gets a push: those
-- with an active group subscription and those subscribed to its subject.
-- One notification per group on the phone (the same tag replaces the last
-- one), so a busy class does not flood the students.

create or replace function public.epsilon_after_group_message()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_role text;
  v_group text;
  v_ids text[];
  v_title text;
  v_body text;
  v_secret text;
  v_base text;
begin
  begin
    v_role := (select u.role from public.users u where u.id = new.sender_id);
    if coalesce(v_role, '') not in ('teacher', 'admin') and not coalesce(new.is_topic, false) then
      return new;
    end if;

    v_secret := (select c.value from public.push_config c where c.key = 'push_secret');
    v_base := (select c.value from public.push_config c where c.key = 'supabase_url');
    if v_secret is null or v_base is null then
      return new;
    end if;

    v_group := (
      select coalesce(nullif(g.name, ''), 'المجموعة')
      from public.chat_groups g where g.id = new.group_id
    );

    v_ids := (
      select array_agg(distinct m.sid)
      from (
        select gs.student_id::text as sid
        from public.group_subscriptions gs
        where gs.group_id = new.group_id
          and gs.status = 'active'
          and (gs.expires_at is null or gs.expires_at > now())
        union
        select ss.student_id::text
        from public.subject_subscriptions ss
        join public.chat_groups g on g.subject_id = ss.subject_id
        where g.id = new.group_id
          and ss.status = 'active'
          and (ss.expires_at is null or ss.expires_at > now())
      ) m
      where m.sid <> new.sender_id::text
    );
    if v_ids is null then
      return new;
    end if;

    v_title := case
      when coalesce(new.is_topic, false) then '📢 بدأت الحصة · ' || v_group
      else v_group
    end;
    v_body := coalesce(nullif(new.sender_name, ''), 'الأستاذ') || ': ' || case
      when coalesce(new.body, '') <> '' then left(new.body, 150)
      when coalesce(new.poll_question, '') <> '' then '📊 ' || left(new.poll_question, 120)
      when coalesce(new.image_url, '') <> '' then '📷 صورة'
      when coalesce(new.audio_url, '') <> '' then '🎤 رسالة صوتية'
      when coalesce(new.video_url, '') <> '' then '🎬 فيديو'
      when coalesce(new.file_url, '') <> '' then '📎 ملف'
      else 'رسالة جديدة'
    end;

    perform net.http_post(
      url := v_base || '/functions/v1/push',
      headers := jsonb_build_object('content-type', 'application/json', 'x-push-secret', v_secret),
      body := jsonb_build_object(
        'user_ids', to_jsonb(v_ids),
        'title', v_title,
        'body', v_body,
        'data', jsonb_build_object(
          'type', 'group',
          'group_id', new.group_id::text,
          'tag', 'group-' || new.group_id::text
        )
      ),
      timeout_milliseconds := 60000
    );
  exception when others then
    -- A push problem never blocks the message.
    null;
  end;
  return new;
end;
$fn$;

drop trigger if exists trg_epsilon_group_message_push on public.chat_messages;
create trigger trg_epsilon_group_message_push
  after insert on public.chat_messages
  for each row execute function public.epsilon_after_group_message();
