-- Lets the admin sign a student out of the app from the panel.
-- The app remembers this number at sign-in; when the admin presses
-- «تسجيل خروج الطالب من جلسته» it goes up by one, and the open app returns to
-- the login screen within half a minute (or as soon as it is reopened).
alter table public.users
  add column if not exists session_epoch integer not null default 0;
