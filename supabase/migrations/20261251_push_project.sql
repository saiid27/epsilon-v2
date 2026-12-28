-- Keep each token paired with the Firebase project that issued it.
-- Existing app tokens continue using the original server credential.
alter table public.users add column if not exists push_project_id text;
notify pgrst, 'reload schema';
