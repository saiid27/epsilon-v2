-- Renaming a subject in the admin panel did not change it everywhere: the
-- app shows the French name (name_fr) when it is set, and copies of the name
-- sit in lessons, chat groups, student files and old sign-ups. A rename now
-- updates all of them. Each copy is updated on its own, so a missing column
-- never blocks saving the subject.

create or replace function public.epsilon_subject_rename_name_fr()
returns trigger
language plpgsql
as $fn$
begin
  -- The name shown to students follows the new name, unless the admin also
  -- changed the French name in the same save.
  if new.name is distinct from old.name
     and new.name_fr is not distinct from old.name_fr
     and coalesce(old.name_fr, '') <> '' then
    new.name_fr := new.name;
  end if;
  return new;
end;
$fn$;

drop trigger if exists trg_epsilon_subject_rename_name_fr on public.subjects;
create trigger trg_epsilon_subject_rename_name_fr
  before update on public.subjects
  for each row execute function public.epsilon_subject_rename_name_fr();

create or replace function public.epsilon_subject_rename_copies()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_shown_old text := coalesce(nullif(old.name_fr, ''), old.name);
  v_shown_new text := coalesce(nullif(new.name_fr, ''), new.name);
begin
  if new.name is not distinct from old.name
     and new.name_fr is not distinct from old.name_fr then
    return new;
  end if;

  begin
    update public.lessons set subject = new.name where subject_id = new.id;
  exception when undefined_column or undefined_table then null;
  end;

  begin
    update public.chat_groups set name = v_shown_new
    where subject_id = new.id
      and coalesce(name, '') in ('', old.name, v_shown_old);
  exception when undefined_column or undefined_table then null;
  end;

  begin
    update public.student_files set subject_name = new.name where subject_id = new.id;
  exception when undefined_column or undefined_table then null;
  end;

  begin
    update public.users u
    set selected_subjects = (
      select coalesce(jsonb_agg(case when x = old.name then new.name else x end), '[]'::jsonb)
      from jsonb_array_elements_text(to_jsonb(u.selected_subjects)) x
    )
    where new.name is distinct from old.name
      and to_jsonb(u.selected_subjects) ? old.name;
  exception when undefined_column or undefined_table or datatype_mismatch then null;
  end;

  return new;
end;
$fn$;

drop trigger if exists trg_epsilon_subject_rename_copies on public.subjects;
create trigger trg_epsilon_subject_rename_copies
  after update on public.subjects
  for each row execute function public.epsilon_subject_rename_copies();

-- Bring the copies in line once with the names as they are now.
update public.lessons l set subject = s.name
from public.subjects s
where l.subject_id = s.id and l.subject is distinct from s.name;

update public.student_files f set subject_name = s.name
from public.subjects s
where f.subject_id = s.id and f.subject_name is distinct from s.name;
