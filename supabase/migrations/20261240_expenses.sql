-- Daily expenses of the center, shown next to the income in the admin overview.
create table if not exists public.expenses (
  id uuid primary key default gen_random_uuid(),
  label text not null default '',
  amount int not null default 0,
  spent_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

alter table public.expenses enable row level security;
drop policy if exists "epsilon_public_expenses" on public.expenses;
create policy "epsilon_public_expenses" on public.expenses
  for all using (true) with check (true);
