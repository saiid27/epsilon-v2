-- The color look of a group chat, chosen by the teacher or the admin.
alter table public.chat_groups
  add column if not exists chat_look text not null default 'blue';
