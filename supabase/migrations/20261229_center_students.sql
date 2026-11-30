-- Students who register at the center (not through the app), with their payments.
create table if not exists public.center_students (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  phone text not null default '',
  course_id uuid references public.courses(id) on delete set null,
  total_due int not null default 0,
  notes text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.center_payments (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.center_students(id) on delete cascade,
  amount int not null default 0,
  paid_at timestamptz not null default now(),
  renews_until timestamptz,
  note text not null default '',
  created_at timestamptz not null default now()
);

alter table public.center_students enable row level security;
alter table public.center_payments enable row level security;
drop policy if exists "epsilon_public_center_students" on public.center_students;
create policy "epsilon_public_center_students" on public.center_students
  for all using (true) with check (true);
drop policy if exists "epsilon_public_center_payments" on public.center_payments;
create policy "epsilon_public_center_payments" on public.center_payments
  for all using (true) with check (true);
