-- The student's WhatsApp number, given when paying, so the admin can reach them.
alter table public.users add column if not exists whatsapp text not null default '';
