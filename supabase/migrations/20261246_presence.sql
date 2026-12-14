-- Students online now: the open app marks the student every minute, and the
-- admin overview counts who was seen in the last few minutes.
alter table public.users
  add column if not exists last_seen_at timestamptz;

create index if not exists users_last_seen_at_idx
  on public.users (last_seen_at);

create or replace function public.touch_presence(p_user uuid)
returns void
language sql
security definer
set search_path = public
as $$
  update public.users set last_seen_at = now() where id = p_user;
$$;

create or replace function public.online_students(p_minutes integer default 5)
returns json
language sql
stable
security definer
set search_path = public
as $$
  select json_build_object(
    'now', count(*) filter (
      where last_seen_at > now() - make_interval(mins => greatest(p_minutes, 1))
    ),
    'hour', count(*) filter (where last_seen_at > now() - interval '1 hour'),
    'today', count(*) filter (where last_seen_at >= date_trunc('day', now()))
  )
  from public.users
  where role = 'student';
$$;

grant execute on function public.touch_presence(uuid) to anon, authenticated;
grant execute on function public.online_students(integer) to anon, authenticated;

notify pgrst, 'reload schema';
