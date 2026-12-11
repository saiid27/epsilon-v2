-- Payment request numbers: EP followed by one running number shared by
-- every kind of request (subjects, groups, section packages, assistant).
create sequence if not exists public.payment_request_seq;

select setval(
  'public.payment_request_seq',
  greatest(
    (select count(*) from public.subject_subscriptions)
    + (select count(*) from public.group_subscriptions)
    + (select count(*) from public.section_feature_subscriptions)
    + (select count(*) from public.assistant_subscriptions),
    1
  )
);

alter table public.subject_subscriptions
  alter column request_ref
  set default ('EP' || lpad(nextval('public.payment_request_seq')::text, 4, '0'));

alter table public.group_subscriptions
  alter column request_ref
  set default ('EP' || lpad(nextval('public.payment_request_seq')::text, 4, '0'));

alter table public.section_feature_subscriptions
  alter column request_ref
  set default ('EP' || lpad(nextval('public.payment_request_seq')::text, 4, '0'));

alter table public.assistant_subscriptions
  add column if not exists request_ref text
  default ('EP' || lpad(nextval('public.payment_request_seq')::text, 4, '0'));
