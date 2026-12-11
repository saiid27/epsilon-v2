-- Daily morning and evening Firebase messages for students (motivating,
-- promotional and teasers that invite them to open the app).
-- Needs 20261230_admin_request_push.sql (push_config) and the "push" function.
--
-- The admin manages everything from the panel (الرسائل اليومية): the texts,
-- the times, on/off, and "send now". pg_cron checks every 10 minutes and
-- sends each slot once a day. Mauritania is on UTC, so times are UTC.
-- {name} in a title or text is replaced with the student's first name by the
-- "push" function (deploy its new version first), once this is turned on:
--   insert into public.push_config values ('personal_names', 'on')
--   on conflict (key) do update set value = 'on';
-- Until then {name} becomes «بطل» so no student ever sees the raw tag.

create extension if not exists pg_net;

create table if not exists public.daily_push_messages (
  id uuid primary key default gen_random_uuid(),
  slot text not null default 'any' check (slot in ('morning', 'evening', 'any')),
  kind text not null default 'motivation',
  title text not null,
  body text not null,
  active boolean not null default true,
  sent_count integer not null default 0,
  last_sent_at timestamptz,
  created_at timestamptz not null default now()
);

-- Kinds: motivation, promo, teaser, quran, dhikr, wisdom, dua.
alter table public.daily_push_messages
  drop constraint if exists daily_push_messages_kind_check;
alter table public.daily_push_messages
  add constraint daily_push_messages_kind_check
  check (kind in ('motivation', 'promo', 'teaser', 'quran', 'dhikr', 'wisdom', 'dua'));

create table if not exists public.daily_push_settings (
  id integer primary key default 1 check (id = 1),
  enabled boolean not null default true,
  morning_time time not null default '08:00',
  evening_time time not null default '20:00',
  audience text not null default 'everyone'
    check (audience in ('students', 'subscribers', 'everyone')),
  last_morning date,
  last_evening date,
  updated_at timestamptz not null default now()
);
insert into public.daily_push_settings (id) values (1) on conflict do nothing;
-- Everyone who has the app receives the daily messages.
alter table public.daily_push_settings alter column audience set default 'everyone';
update public.daily_push_settings set audience = 'everyone' where audience = 'students';

create table if not exists public.daily_push_log (
  id bigserial primary key,
  slot text not null,
  message_id uuid,
  title text not null,
  recipients integer not null default 0,
  manual boolean not null default false,
  sent_at timestamptz not null default now()
);

-- Same open access as the rest of the admin tables (the app checks roles).
alter table public.daily_push_messages enable row level security;
alter table public.daily_push_settings enable row level security;
alter table public.daily_push_log enable row level security;
do $$
begin
  drop policy if exists daily_push_messages_all on public.daily_push_messages;
  create policy daily_push_messages_all on public.daily_push_messages
    for all using (true) with check (true);
  drop policy if exists daily_push_settings_all on public.daily_push_settings;
  create policy daily_push_settings_all on public.daily_push_settings
    for all using (true) with check (true);
  drop policy if exists daily_push_log_read on public.daily_push_log;
  create policy daily_push_log_read on public.daily_push_log
    for select using (true);
end $$;
grant select, insert, update, delete on public.daily_push_messages to anon, authenticated;
grant select, insert, update, delete on public.daily_push_settings to anon, authenticated;
grant select on public.daily_push_log to anon, authenticated;

-- Sends one slot now. Returns how many students it was sent to.
-- A manual send ("send now" in the panel) is limited to one per 10 minutes.
create or replace function public.epsilon_daily_push(
  which text,
  is_manual boolean default false
) returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  secret text;
  base text;
  s public.daily_push_settings;
  m public.daily_push_messages;
  ids text[];
  chunk text[];
  personal text;
  t_title text;
  t_body text;
  i integer;
  total integer := 0;
begin
  if which not in ('morning', 'evening') then
    raise exception 'slot must be morning or evening';
  end if;
  if is_manual and exists (
    select 1 from public.daily_push_log l
    where l.manual and l.sent_at > now() - interval '10 minutes'
  ) then
    raise exception 'انتظر 10 دقائق بين كل إرسال يدوي';
  end if;

  select value into secret from public.push_config where key = 'push_secret';
  select value into base from public.push_config where key = 'supabase_url';
  if secret is null or base is null then
    raise exception 'push_config is missing push_secret or supabase_url';
  end if;
  select value into personal from public.push_config where key = 'personal_names';
  select * into s from public.daily_push_settings where id = 1;

  -- The least-sent active message of this slot (ties broken at random), so
  -- every message goes out before any repeats.
  select * into m from public.daily_push_messages
  where active and slot in (which, 'any')
  order by sent_count, coalesce(last_sent_at, 'epoch'), random()
  limit 1;
  if m.id is null then
    return 0;
  end if;

  select array_agg(u.id::text) into ids
  from public.users u
  where coalesce(u.push_token, '') <> ''
    and coalesce(u.status, 'active') not in ('blocked', 'frozen', 'rejected')
    and (
      coalesce(s.audience, 'students') = 'everyone'
      or (u.role = 'student' and (
        coalesce(s.audience, 'students') = 'students'
        or exists (
          select 1 from public.subject_subscriptions x
          where x.student_id = u.id and x.status = 'active'
            and (x.expires_at is null or x.expires_at > now())
        )
      ))
    );
  ids := coalesce(ids, '{}');
  t_title := m.title;
  t_body := m.body;
  if coalesce(personal, '') <> 'on' then
    t_title := replace(t_title, '{name}', 'بطل');
    t_body := replace(t_body, '{name}', 'بطل');
  end if;

  -- 100 students per call, so each call finishes quickly.
  i := 1;
  while i <= coalesce(array_length(ids, 1), 0) loop
    chunk := ids[i : i + 99];
    perform net.http_post(
      url := base || '/functions/v1/push',
      headers := jsonb_build_object(
        'content-type', 'application/json',
        'x-push-secret', secret
      ),
      body := jsonb_build_object(
        'user_ids', to_jsonb(chunk),
        'title', t_title,
        'body', t_body,
        'data', jsonb_build_object('type', 'daily', 'slot', which)
      )
    );
    total := total + array_length(chunk, 1);
    i := i + 100;
  end loop;

  update public.daily_push_messages
    set sent_count = sent_count + 1, last_sent_at = now()
    where id = m.id;
  insert into public.daily_push_log (slot, message_id, title, recipients, manual)
    values (which, m.id, m.title, total, is_manual);
  if not is_manual then
    if which = 'morning' then
      update public.daily_push_settings set last_morning = current_date where id = 1;
    else
      update public.daily_push_settings set last_evening = current_date where id = 1;
    end if;
  end if;
  return total;
end;
$$;
grant execute on function public.epsilon_daily_push(text, boolean) to anon, authenticated;

-- Called by pg_cron every 10 minutes: sends each slot once, within two hours
-- after its time (so a short outage does not skip the day).
create or replace function public.epsilon_daily_push_tick()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  s public.daily_push_settings;
  now_t time := (now() at time zone 'UTC')::time;
  today date := (now() at time zone 'UTC')::date;
begin
  select * into s from public.daily_push_settings where id = 1;
  if s.id is null or not s.enabled then
    return;
  end if;
  if (s.last_morning is null or s.last_morning < today)
     and now_t >= s.morning_time
     and now_t < s.morning_time + interval '2 hours' then
    perform public.epsilon_daily_push('morning', false);
  end if;
  if (s.last_evening is null or s.last_evening < today)
     and now_t >= s.evening_time
     and now_t < s.evening_time + interval '2 hours' then
    perform public.epsilon_daily_push('evening', false);
  end if;
exception when others then
  raise notice 'daily push skipped: %', sqlerrm;
end;
$$;

do $$
begin
  create extension if not exists pg_cron;
  perform cron.unschedule('epsilon-daily-push')
    from cron.job where jobname = 'epsilon-daily-push';
  perform cron.schedule(
    'epsilon-daily-push',
    '*/10 * * * *',
    $cron$select public.epsilon_daily_push_tick();$cron$
  );
exception when others then
  raise notice 'pg_cron is not available: %', sqlerrm;
end $$;

-- Starter messages: each is added once (by its title), so running this file
-- again only adds the missing ones. The admin edits them later.
insert into public.daily_push_messages (slot, kind, title, body)
select v.slot, v.kind, v.title, v.body
from (values
  -- Morning: motivation
  ('morning', 'motivation', 'صباح النجاح يا {name} ☀️', 'كل يوم تدرس فيه هو خطوة نحو حلمك. ابدأ يومك بدرس واحد فقط على Epsilon، والباقي يأتي بسهولة.'),
  ('morning', 'motivation', 'صباح الخير يا بطل 💪', 'المتفوقون ليسوا أذكى منك، هم فقط لم يتوقفوا. 20 دقيقة مراجعة الآن تصنع الفرق في الامتحان.'),
  ('morning', 'motivation', 'يوم جديد = فرصة جديدة 🌱', 'ما لم تفهمه أمس يمكنك فهمه اليوم. افتح درسك وشاهد الشرح مرة أخرى.'),
  ('morning', 'motivation', 'قهوتك + درس = يوم ناجح ☕', 'ابدأ بالأصعب وأنت في كامل تركيزك صباحاً. دروسك تنتظرك في Epsilon.'),
  ('morning', 'motivation', 'الباك يقترب كل يوم 📅', 'كل صباح تؤجل فيه المراجعة يصبح الضغط أكبر. خطوة صغيرة اليوم أفضل من سهر طويل غداً.'),
  ('morning', 'motivation', '{name}، أنت أقرب مما تظن ✨', 'النجاح تراكم أيام عادية مليئة بالجهد. اجعل اليوم واحداً منها.'),
  ('morning', 'motivation', 'نصيحة الصباح 🧠', 'راجع ملخص Résumés قبل أن تحل التمارين؛ الفهم أولاً ثم التطبيق. كل ملخصاتك داخل التطبيق.'),
  -- Morning: promo
  ('morning', 'promo', 'اشتراكك = أساتذة متميزون معك 24/24 🎓', 'شروحات فيديو، ملخصات، تمارين ومجموعات متابعة. اشترك في مادتك الآن من داخل Epsilon.'),
  ('morning', 'promo', 'المجموعات بدأت 👥', 'انضم إلى مجموعة مادتك وتابع مع أستاذك وزملائك كل أسبوع. الأماكن محدودة!'),
  ('morning', 'promo', 'المساعد الذكي في جيبك 🤖', 'سؤال في الرياضيات أو الفيزياء؟ اسأل مساعد Epsilon الذكي واحصل على شرح خطوة بخطوة.'),
  -- Evening: motivation
  ('evening', 'motivation', 'مساء الخير يا {name} 🌙', 'قبل النوم: راجع ما درسته اليوم 10 دقائق فقط. الدماغ يثبّت المعلومات أثناء النوم!'),
  ('evening', 'motivation', 'كيف كان يومك الدراسي؟ 📖', 'إن درست اليوم فأحسنت، وإن لم تفعل فما زال هناك وقت لدرس واحد قصير.'),
  ('evening', 'motivation', 'تمرين واحد قبل النوم ✍️', 'حل تمريناً واحداً الليلة يجعلك تستيقظ أكثر ثقة. التمارين جاهزة في دروسك.'),
  ('evening', 'motivation', 'لا تقارن نفسك بأحد 🌟', 'قارن نفسك بنفسك أمس فقط. هل تقدمت اليوم ولو قليلاً؟ هذا هو النجاح.'),
  ('evening', 'motivation', 'تعبت اليوم؟ 😌', 'هذا التعب هو ثمن النجاح الذي ستفرح به يوم النتائج. نم مبكراً وابدأ غداً بقوة.'),
  ('evening', 'motivation', 'خطة الغد تبدأ الليلة 🗒️', 'اختر الآن الدرس الذي ستدرسه غداً، وستوفر نصف ساعة من التردد صباحاً.'),
  -- Evening: promo
  ('evening', 'promo', 'شاهد دروسك بدون إنترنت 📥', 'نزّل فيديوهات دروسك وملفاتك داخل التطبيق وراجعها في أي وقت، حتى بدون رصيد.'),
  ('evening', 'promo', 'شارك ملخصاتك واربح 🎁', 'ارفع ملفاتك في الأرشيف، وعند قبولها يزيد رصيد مساعدك الذكي مجاناً.'),
  ('evening', 'promo', 'ادعُ صديقك إلى Epsilon 🤝', 'الدراسة مع صديق أسهل وأمتع. شارك التطبيق مع زملائك في القسم.'),
  -- Teasers (any time)
  ('any', 'teaser', 'هناك شيء جديد ينتظرك 👀', 'أُضيف محتوى جديد إلى Epsilon. افتح التطبيق واكتشفه قبل زملائك!'),
  ('any', 'teaser', '{name}، لديك درس لم تكمله ⏳', 'عد إلى حيث توقفت، الشرح بانتظارك في دروسك.'),
  ('any', 'teaser', 'سؤال سريع ❓', 'هل تستطيع حل تمرين اليوم في أقل من 10 دقائق؟ افتح التطبيق وجرّب!'),
  ('any', 'teaser', 'زملاؤك يدرسون الآن 🔥', 'لا تدعهم يسبقونك. ادخل وتابع درسك التالي.'),
  ('any', 'teaser', 'اشتقنا لك 💙', 'مرّ وقت منذ آخر زيارة. دروسك وملخصاتك كلها بانتظارك في Epsilon.'),
  ('any', 'teaser', 'ملفات جديدة في الأرشيف 📂', 'زملاؤك شاركوا ملخصات ومراجعات جديدة. ألقِ نظرة الآن.'),
  ('any', 'teaser', 'هل تعرف هذه الحيلة؟ 💡', 'في Epsilon يمكنك فتح الملخص والتمارين مباشرة من قائمة الدروس. جرّبها الآن.'),
  ('any', 'teaser', 'اختبر نفسك الليلة 🎯', 'اختبارات جديدة متاحة. اعرف مستواك الحقيقي قبل الامتحان.'),
  -- Morning remembrances (أذكار الصباح)
  ('morning', 'dhikr', 'أذكار الصباح 🌅', 'أصبحنا وأصبح الملك لله، والحمد لله، لا إله إلا الله وحده لا شريك له. صباحك بركة وتوفيق يا {name}.'),
  ('morning', 'dhikr', 'ابدأ يومك بذكر الله ☀️', 'اللهم بك أصبحنا، وبك أمسينا، وبك نحيا، وبك نموت، وإليك النشور.'),
  ('morning', 'dhikr', 'حصّن يومك 🤍', 'بسم الله الذي لا يضر مع اسمه شيء في الأرض ولا في السماء وهو السميع العليم (ثلاث مرات).'),
  ('morning', 'dhikr', 'رضيت بالله ربا 🌿', 'رضيت بالله ربا، وبالإسلام دينا، وبمحمد ﷺ نبيا. ثم توكل على الله وابدأ درسك.'),
  ('morning', 'dhikr', 'دعاء الصباح للطالب 📚', 'اللهم إني أسألك علما نافعا، ورزقا طيبا، وعملا متقبلا.'),
  ('morning', 'dhikr', 'يا حي يا قيوم 🤲', 'يا حي يا قيوم برحمتك أستغيث، أصلح لي شأني كله، ولا تكلني إلى نفسي طرفة عين.'),
  -- Evening remembrances (أذكار المساء)
  ('evening', 'dhikr', 'أذكار المساء 🌙', 'أمسينا وأمسى الملك لله، والحمد لله، لا إله إلا الله وحده لا شريك له. مساؤك طمأنينة يا {name}.'),
  ('evening', 'dhikr', 'مساء الذكر والسكينة ✨', 'اللهم بك أمسينا، وبك أصبحنا، وبك نحيا، وبك نموت، وإليك المصير.'),
  ('evening', 'dhikr', 'حصّن ليلتك 🤍', 'أعوذ بكلمات الله التامات من شر ما خلق (ثلاث مرات).'),
  ('evening', 'dhikr', 'قبل أن تنام 🌌', 'اقرأ آية الكرسي، ثم قل: باسمك اللهم أموت وأحيا. نوما هنيئا وغدا أجمل.'),
  ('evening', 'dhikr', 'سبحان الله وبحمده 💚', 'من قالها مئة مرة حُطّت خطاياه وإن كانت مثل زبد البحر. جرّبها الآن بعد مراجعتك.'),
  -- Quran
  ('morning', 'quran', '﴿وَقُل رَّبِّ زِدْنِي عِلْمًا﴾ 📖', 'دعاء علّمه الله لنبيه ﷺ. اجعله شعارك اليوم وأنت تفتح دروسك. [طه: 114]'),
  ('any', 'quran', '﴿إِنَّ مَعَ الْعُسْرِ يُسْرًا﴾', 'إن كان الدرس صعبا اليوم فبعد الصبر فهم ونجاح بإذن الله. [الشرح: 6]'),
  ('any', 'quran', '﴿وَأَن لَّيْسَ لِلْإِنسَانِ إِلَّا مَا سَعَىٰ﴾', 'جهدك اليوم هو نتيجتك غدا. اسعَ والله لا يضيع تعبك. [النجم: 39]'),
  ('morning', 'quran', '﴿يَرْفَعِ اللَّهُ الَّذِينَ آمَنُوا مِنكُمْ وَالَّذِينَ أُوتُوا الْعِلْمَ دَرَجَاتٍ﴾', 'العلم رفعة في الدنيا والآخرة. ابدأ يومك بنية طلب العلم. [المجادلة: 11]'),
  ('any', 'quran', '﴿وَمَا تَوْفِيقِي إِلَّا بِاللَّهِ﴾', 'عليه توكلت وإليه أنيب. خذ بالأسباب وادرس، والتوفيق من الله. [هود: 88]'),
  ('evening', 'quran', '﴿لَا يُكَلِّفُ اللَّهُ نَفْسًا إِلَّا وُسْعَهَا﴾', 'لا تحمّل نفسك فوق طاقتها؛ قليل دائم خير من كثير منقطع. [البقرة: 286]'),
  ('any', 'quran', '﴿رَبِّ اشْرَحْ لِي صَدْرِي وَيَسِّرْ لِي أَمْرِي﴾', 'دعاء موسى عليه السلام، قله قبل المراجعة وقبل الامتحان. [طه: 25-26]'),
  ('evening', 'quran', '﴿وَلَا تَيْأَسُوا مِن رَّوْحِ اللَّهِ﴾', 'مهما تأخرت في المراجعة، الباب ما زال مفتوحا. ابدأ الليلة ولو بدرس واحد. [يوسف: 87]'),
  ('any', 'quran', '﴿وَالَّذِينَ جَاهَدُوا فِينَا لَنَهْدِيَنَّهُمْ سُبُلَنَا﴾', 'من اجتهد هداه الله إلى الطريق. واصل يا {name}. [العنكبوت: 69]'),
  ('any', 'quran', '﴿فَإِذَا عَزَمْتَ فَتَوَكَّلْ عَلَى اللَّهِ﴾', 'اعزم على خطتك الدراسية اليوم، وتوكل على الله. [آل عمران: 159]'),
  -- Hadith and wisdom (حكم)
  ('morning', 'wisdom', 'طريقك إلى الجنة 🌟', 'قال ﷺ: «من سلك طريقا يلتمس فيه علما سهّل الله له به طريقا إلى الجنة». رواه مسلم.'),
  ('any', 'wisdom', 'احرص على ما ينفعك 💡', 'قال ﷺ: «احرص على ما ينفعك، واستعن بالله ولا تعجز». رواه مسلم.'),
  ('evening', 'wisdom', 'حكمة الليلة 🌙', 'بقدر الكدّ تُكتسب المعالي، ومن طلب العلا سهر الليالي.'),
  ('any', 'wisdom', 'حكمة اليوم 🪨', 'قطرة الماء تثقب الصخر لا بالقوة ولكن بالتكرار. راجع قليلا كل يوم.'),
  ('morning', 'wisdom', 'من جدّ وجد 🌾', 'من جدّ وجد، ومن زرع حصد، ومن سار على الدرب وصل.'),
  ('any', 'wisdom', 'العلم نور ✨', 'قال الإمام الشافعي: شكوت إلى وكيع سوء حفظي، فأرشدني إلى ترك المعاصي، وأخبرني بأن العلم نور، ونور الله لا يُهدى لعاصي.'),
  ('any', 'wisdom', 'العلم في الصغر 🖋️', 'العلم في الصغر كالنقش على الحجر. ما تتعلمه اليوم يبقى معك العمر كله.'),
  -- Prayers for success (دعاء بالتوفيق)
  ('morning', 'dua', 'دعاء التيسير 🤲', 'اللهم لا سهل إلا ما جعلته سهلا، وأنت تجعل الحزن إذا شئت سهلا. وفقك الله يا {name}.'),
  ('evening', 'dua', 'دعاء بالتوفيق 🤲', 'اللهم انفعني بما علمتني، وعلمني ما ينفعني، وزدني علما. نسأل الله لك النجاح والتفوق.'),
  ('any', 'dua', 'دعاء قبل المذاكرة 📖', 'اللهم إني أستودعك ما قرأت وما حفظت وما تعلمت، فردّه إليّ عند حاجتي إليه.'),
  ('evening', 'dua', 'دعوة لك من Epsilon 💙', 'رب يسّر ولا تعسّر، وتمّم بالخير. نسأل الله أن يكتب لك النجاح في امتحاناتك يا {name}.'),
  ('morning', 'dua', 'دعاء الخروج للدراسة 🚶', 'بسم الله، توكلت على الله، ولا حول ولا قوة إلا بالله. يوم موفق بإذن الله.')
) as v(slot, kind, title, body)
where not exists (
  select 1 from public.daily_push_messages d where d.title = v.title
);
