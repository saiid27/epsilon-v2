-- Any number of teachers linked to a group by the admin.
alter table public.chat_groups
  add column if not exists teacher_ids uuid[] not null default '{}';
