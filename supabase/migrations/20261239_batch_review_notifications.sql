-- One notification per student per review, listing every subject approved
-- or rejected together, instead of one notification per subject.
create or replace function public.epsilon_after_subject_batch_review()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
  t text;
  b text;
begin
  for r in
    select n.student_id,
           n.status,
           coalesce(nullif(max(n.rejection_reason), ''), 'الوصل غير واضح') as reason,
           string_agg(coalesce(s.name, 'المادة'), '، ' order by s.name) as names
    from new_rows n
    join old_rows o on o.id = n.id
    left join public.subjects s on s.id = n.subject_id
    where n.status is distinct from o.status
      and n.status in ('active', 'rejected')
    group by n.student_id, n.status
  loop
    if r.status = 'active' then
      t := 'تم تفعيل اشتراكك';
      b := 'يمكنك الآن الوصول إلى جميع الدروس والجلسات في: ' || r.names || '.';
    else
      t := 'تم رفض طلبك';
      b := r.reason || ' • ' || r.names || ' • اضغط لإعادة رفع الوصل';
    end if;
    insert into public.notifications(user_id, kind, title, body)
    values (r.student_id, 'subscription_' || r.status, t, b);
    if to_regprocedure('public.epsilon_push_student(uuid,text,text)') is not null then
      execute 'select public.epsilon_push_student($1, $2, $3)'
        using r.student_id, t, b;
    end if;
  end loop;
  return null;
end;
$$;

drop trigger if exists trg_epsilon_after_subscription_review on public.subject_subscriptions;
create trigger trg_epsilon_after_subscription_review
  after update on public.subject_subscriptions
  referencing new table as new_rows old table as old_rows
  for each statement execute function public.epsilon_after_subject_batch_review();
