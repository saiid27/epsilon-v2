-- When an admin approves or rejects a student's request, the student gets
-- the in-app notification AND a phone (Firebase) push. Covers subject
-- subscriptions, group subscriptions and section packages, and a paid
-- account that gets activated.
-- Needs supabase/migrations/20261230_admin_request_push.sql (push_config).

-- Sends a push to one student's phone. Never blocks the caller.
create or replace function public.epsilon_push_student(
  target uuid,
  push_title text,
  push_body text
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  secret text;
  base text;
begin
  begin
    select value into secret from public.push_config where key = 'push_secret';
    select value into base from public.push_config where key = 'supabase_url';
    if secret is null or base is null then
      return;
    end if;
    if not exists (
      select 1 from public.users where id = target and push_token <> ''
    ) then
      return;
    end if;
    perform net.http_post(
      url := base || '/functions/v1/push',
      headers := jsonb_build_object(
        'content-type', 'application/json',
        'x-push-secret', secret
      ),
      body := jsonb_build_object(
        'user_ids', jsonb_build_array(target::text),
        'title', push_title,
        'body', push_body
      )
    );
  exception when others then
    null;
  end;
end;
$$;

-- Shared review logic for the three request tables.
create or replace function public.epsilon_after_request_review()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  item_name text;
  t text;
  b text;
begin
  if new.status = old.status then
    return new;
  end if;

  if tg_table_name = 'subject_subscriptions' then
    select name into item_name from public.subjects where id = new.subject_id;
    item_name := coalesce(item_name, 'المادة');
  elsif tg_table_name = 'group_subscriptions' then
    item_name := 'المجموعة';
  else
    item_name := 'الباقة';
  end if;

  if new.status = 'active' then
    t := 'تم تفعيل اشتراكك';
    b := 'يمكنك الآن الوصول إلى ' || item_name || '.';
    insert into public.notifications(user_id, kind, title, body)
    values (new.student_id, 'subscription_active', t, b);
    perform public.epsilon_push_student(new.student_id, t, b);
  elsif new.status = 'rejected' then
    t := 'تم رفض طلبك';
    b := coalesce(nullif(new.rejection_reason, ''), 'الوصل غير واضح') || ' • ' || item_name;
    insert into public.notifications(user_id, kind, title, body)
    values (new.student_id, 'subscription_rejected', t, b);
    perform public.epsilon_push_student(new.student_id, t, b);
  end if;
  return new;
end;
$$;

drop trigger if exists trg_epsilon_after_subscription_review on public.subject_subscriptions;
create trigger trg_epsilon_after_subscription_review
  after update on public.subject_subscriptions
  for each row execute function public.epsilon_after_request_review();

drop trigger if exists trg_epsilon_after_group_review on public.group_subscriptions;
create trigger trg_epsilon_after_group_review
  after update on public.group_subscriptions
  for each row execute function public.epsilon_after_request_review();

drop trigger if exists trg_epsilon_after_feature_review on public.section_feature_subscriptions;
create trigger trg_epsilon_after_feature_review
  after update on public.section_feature_subscriptions
  for each row execute function public.epsilon_after_request_review();

-- A paid account that was waiting is activated: tell the student.
create or replace function public.epsilon_after_account_activated()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  t text := 'تم تفعيل حسابك';
  b text := 'تم قبول دفعتك، يمكنك الآن استعمال التطبيق كاملاً.';
begin
  if new.status = 'active' and old.status = 'pending' and new.role = 'student' then
    insert into public.notifications(user_id, kind, title, body)
    values (new.id, 'subscription_active', t, b);
    perform public.epsilon_push_student(new.id, t, b);
  end if;
  return new;
end;
$$;

drop trigger if exists trg_epsilon_after_account_activated on public.users;
create trigger trg_epsilon_after_account_activated
  after update of status on public.users
  for each row execute function public.epsilon_after_account_activated();
