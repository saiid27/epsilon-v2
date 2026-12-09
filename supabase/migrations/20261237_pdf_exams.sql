-- PDF exams: the admin sends a PDF, each student solves it and uploads a PDF
-- answer from their account, and the admin grades it.

alter table public.quizzes add column if not exists exam_format text not null default 'app';
alter table public.quizzes drop constraint if exists quizzes_exam_format_check;
alter table public.quizzes add constraint quizzes_exam_format_check
  check (exam_format in ('app', 'pdf'));
alter table public.quizzes add column if not exists pdf_url text not null default '';

create table if not exists public.quiz_submissions (
  id uuid primary key default gen_random_uuid(),
  quiz_id uuid not null references public.quizzes(id) on delete cascade,
  student_id uuid not null references public.users(id) on delete cascade,
  file_url text not null,
  file_name text not null default '',
  submitted_at timestamptz not null default now(),
  grade numeric,
  max_grade numeric not null default 20,
  feedback text not null default '',
  graded_at timestamptz,
  unique (quiz_id, student_id)
);

alter table public.quiz_submissions enable row level security;
drop policy if exists "epsilon_public_read_quiz_submissions" on public.quiz_submissions;
drop policy if exists "epsilon_public_insert_quiz_submissions" on public.quiz_submissions;
drop policy if exists "epsilon_public_update_quiz_submissions" on public.quiz_submissions;
drop policy if exists "epsilon_public_delete_quiz_submissions" on public.quiz_submissions;
create policy "epsilon_public_read_quiz_submissions" on public.quiz_submissions for select using (true);
create policy "epsilon_public_insert_quiz_submissions" on public.quiz_submissions for insert with check (true);
create policy "epsilon_public_update_quiz_submissions" on public.quiz_submissions for update using (true) with check (true);
create policy "epsilon_public_delete_quiz_submissions" on public.quiz_submissions for delete using (true);

-- Files (exam PDFs and student answers) live in a public bucket, like receipts.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('exam-files', 'exam-files', true, 10485760, array['application/pdf'])
on conflict (id) do update set public = true, file_size_limit = 10485760;

drop policy if exists "epsilon_exam_files_insert" on storage.objects;
drop policy if exists "epsilon_exam_files_read" on storage.objects;
create policy "epsilon_exam_files_insert" on storage.objects
  for insert to anon, authenticated with check (bucket_id = 'exam-files');
create policy "epsilon_exam_files_read" on storage.objects
  for select to anon, authenticated using (bucket_id = 'exam-files');
