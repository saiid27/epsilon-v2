-- Screenshots / screen recordings the app caught, so the admin sees who.
create table if not exists public.security_violations (
  id uuid primary key default gen_random_uuid(),
  student_id uuid references public.users(id) on delete cascade,
  kind text not null,          -- screenshot, recording
  platform text,               -- ios, android, web-desktop, ...
  created_at timestamptz not null default now()
);
create index if not exists security_violations_student_idx
  on public.security_violations (student_id, created_at desc);
alter table public.security_violations enable row level security;
drop policy if exists security_violations_insert on public.security_violations;
create policy security_violations_insert on public.security_violations
  for insert with check (true);
drop policy if exists security_violations_read on public.security_violations;
create policy security_violations_read on public.security_violations
  for select using (true);
grant select, insert on public.security_violations to anon, authenticated;
notify pgrst, 'reload schema';
