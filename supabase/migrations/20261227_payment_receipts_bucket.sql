-- Payment receipts are uploaded as files (not text in the database).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('payment-receipts', 'payment-receipts', true, 10485760,
        array['image/png', 'image/jpeg', 'image/webp'])
on conflict (id) do update set public = true, file_size_limit = 10485760;

drop policy if exists "epsilon_receipts_insert" on storage.objects;
drop policy if exists "epsilon_receipts_read" on storage.objects;
create policy "epsilon_receipts_insert" on storage.objects
  for insert to anon, authenticated with check (bucket_id = 'payment-receipts');
create policy "epsilon_receipts_read" on storage.objects
  for select to anon, authenticated using (bucket_id = 'payment-receipts');
