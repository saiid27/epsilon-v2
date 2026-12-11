-- Lesson summaries, solved exercises and exam files: the storage bucket and
-- the lesson columns they are saved in. Safe to run more than once.

alter table public.lessons add column if not exists resumes_pdf_url text not null default '';
alter table public.lessons add column if not exists exercises_url text not null default '';

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'exam-files', 'exam-files', true, 10485760,
  array['application/pdf', 'image/png', 'image/jpeg', 'image/webp']
)
on conflict (id) do update set
  public = true,
  file_size_limit = 10485760,
  allowed_mime_types = array['application/pdf', 'image/png', 'image/jpeg', 'image/webp'];

drop policy if exists "epsilon_exam_files_insert" on storage.objects;
drop policy if exists "epsilon_exam_files_read" on storage.objects;
create policy "epsilon_exam_files_insert" on storage.objects
  for insert to anon, authenticated with check (bucket_id = 'exam-files');
create policy "epsilon_exam_files_read" on storage.objects
  for select to anon, authenticated using (bucket_id = 'exam-files');
