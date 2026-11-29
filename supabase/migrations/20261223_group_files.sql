-- Files in a group (documents, PDF, Word, slides), kept in the chat-files bucket.
alter table public.chat_messages add column if not exists file_url text not null default '';
alter table public.chat_messages add column if not exists file_name text not null default '';

insert into storage.buckets (id, name, public, file_size_limit)
values ('chat-files', 'chat-files', true, 26214400)
on conflict (id) do update set public = true, file_size_limit = 26214400;

drop policy if exists "epsilon_chat_files_insert" on storage.objects;
create policy "epsilon_chat_files_insert" on storage.objects
  for insert to anon, authenticated with check (bucket_id = 'chat-files');
drop policy if exists "epsilon_chat_files_read" on storage.objects;
create policy "epsilon_chat_files_read" on storage.objects
  for select to anon, authenticated using (bucket_id = 'chat-files');
