-- A short description of the group, shown in the group info page.
alter table public.chat_groups
  add column if not exists description text not null default '';
