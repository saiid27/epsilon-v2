-- A lesson topic that the teacher posts in the group (shown highlighted).
alter table public.chat_messages
  add column if not exists is_topic boolean not null default false;
