-- When a new student joins, every admin's phone gets a motivating message.
-- Needs 20261233_approval_push.sql (epsilon_push_student helper).

create or replace function public.epsilon_after_student_joined()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  admin_row record;
  t text := 'انضمام طالب جديد 🎓';
  b text;
begin
  if new.role = 'student' then
    b := 'انضم ' || coalesce(nullif(new.name, ''), 'طالب جديد')
      || ' إلى عائلة Epsilon Education. مرحباً به، ورحلة علم موفقة لكل طالب معنا!';
    for admin_row in
      select id from public.users where role = 'admin' and push_token <> ''
    loop
      perform public.epsilon_push_student(admin_row.id, t, b);
    end loop;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_epsilon_after_student_joined on public.users;
create trigger trg_epsilon_after_student_joined
  after insert on public.users
  for each row execute function public.epsilon_after_student_joined();
