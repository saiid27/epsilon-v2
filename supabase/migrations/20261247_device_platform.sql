-- The kind of device each student uses (android, ios, web-android, web-ios,
-- web-desktop) and the app release, written by the app at sign-in.
alter table public.users add column if not exists device_platform text;
alter table public.users add column if not exists app_release integer;
notify pgrst, 'reload schema';
