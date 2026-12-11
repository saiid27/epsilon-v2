part of '../main.dart';

/// Morning and evening phone messages (Firebase): the admin sets the times,
/// who receives them, and the texts (motivating, promotional, teasers).
/// The server sends one message per slot per day; see
/// supabase/migrations/20261244_daily_push.sql.
class AdminDailyPushPage extends StatefulWidget {
  const AdminDailyPushPage({super.key});

  @override
  State<AdminDailyPushPage> createState() => _AdminDailyPushPageState();
}

class _AdminDailyPushPageState extends State<AdminDailyPushPage> {
  static const kinds = {
    'motivation': ('تحفيزية', EpsTone.green, Icons.bolt_rounded),
    'promo': ('دعائية', EpsTone.blue, Icons.campaign_rounded),
    'teaser': ('تشويقية', EpsTone.orange, Icons.auto_awesome_rounded),
    'quran': ('آية قرآنية', EpsTone.green, Icons.menu_book_rounded),
    'dhikr': ('أذكار', EpsTone.blue, Icons.wb_twilight_rounded),
    'wisdom': ('حكمة', EpsTone.gray, Icons.lightbulb_outline_rounded),
    'dua': ('دعاء بالتوفيق', EpsTone.orange, Icons.volunteer_activism_rounded),
  };
  static const slots = {
    'morning': ('الصباح', Icons.wb_sunny_rounded),
    'evening': ('المساء', Icons.nightlight_round),
    'any': ('الصباح أو المساء', Icons.schedule_rounded),
  };

  SupabaseClient get db => LearnScope.read(context).repo.client;

  bool loading = true;
  String error = '';
  bool enabled = true;
  TimeOfDay morning = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay evening = const TimeOfDay(hour: 20, minute: 0);
  String audience = 'everyone';
  List<Map<String, dynamic>> messages = [];
  List<Map<String, dynamic>> log = [];
  String sending = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  static TimeOfDay _time(Object? v, TimeOfDay fallback) {
    final parts = '${v ?? ''}'.split(':');
    if (parts.length < 2) return fallback;
    return TimeOfDay(
      hour: int.tryParse(parts[0]) ?? fallback.hour,
      minute: int.tryParse(parts[1]) ?? fallback.minute,
    );
  }

  static String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> load() async {
    setState(() {
      loading = true;
      error = '';
    });
    try {
      final s = await db
          .from('daily_push_settings')
          .select()
          .eq('id', 1)
          .maybeSingle();
      final m = await db
          .from('daily_push_messages')
          .select()
          .order('created_at');
      final l = await db
          .from('daily_push_log')
          .select()
          .order('sent_at', ascending: false)
          .limit(10);
      if (!mounted) return;
      setState(() {
        if (s != null) {
          enabled = s['enabled'] != false;
          morning = _time(s['morning_time'], morning);
          evening = _time(s['evening_time'], evening);
          audience = '${s['audience'] ?? 'everyone'}';
        }
        messages = List<Map<String, dynamic>>.from(m);
        log = List<Map<String, dynamic>>.from(l);
        loading = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      final missing = '$e'.contains('daily_push');
      setState(() {
        loading = false;
        error = missing
            ? 'جداول الرسائل اليومية غير موجودة بعد. نفّذ ملف '
                  'supabase/migrations/20261244_daily_push.sql في Supabase '
                  '(SQL Editor) ثم حدّث الصفحة.'
            : 'تعذر التحميل: ${friendlyApiError(e)}';
      });
    }
  }

  void say(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> saveSettings() async {
    try {
      await db.from('daily_push_settings').upsert({
        'id': 1,
        'enabled': enabled,
        'morning_time': _hhmm(morning),
        'evening_time': _hhmm(evening),
        'audience': audience,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      say('تم حفظ الإعدادات');
    } on Object catch (e) {
      say('تعذر الحفظ: ${friendlyApiError(e)}');
    }
  }

  Future<void> pickTime(bool isMorning) async {
    final t = await showTimePicker(
      context: context,
      initialTime: isMorning ? morning : evening,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (t == null) return;
    setState(() => isMorning ? morning = t : evening = t);
    await saveSettings();
  }

  Future<void> sendNow(String slot) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('إرسال رسالة ${slots[slot]!.$1} الآن؟'),
        content: const Text(
          'ستصل رسالة واحدة من القائمة إلى هواتف كل الطلاب المحددين الآن.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('إرسال'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => sending = slot);
    try {
      final n = await db.rpc(
        'epsilon_daily_push',
        params: {'which': slot, 'is_manual': true},
      );
      say('أُرسلت إلى $n طالب');
      await load();
    } on Object catch (e) {
      say('تعذر الإرسال: ${friendlyApiError(e)}');
    } finally {
      if (mounted) setState(() => sending = '');
    }
  }

  Future<void> edit([Map<String, dynamic>? m]) async {
    final title = TextEditingController(text: '${m?['title'] ?? ''}');
    final body = TextEditingController(text: '${m?['body'] ?? ''}');
    var slot = '${m?['slot'] ?? 'morning'}';
    var kind = '${m?['kind'] ?? 'motivation'}';
    final saved = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setDialog) => AlertDialog(
          title: Text(m == null ? 'رسالة جديدة' : 'تعديل الرسالة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: slot,
                  decoration: const InputDecoration(labelText: 'الوقت'),
                  items: [
                    for (final e in slots.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value.$1)),
                  ],
                  onChanged: (v) => setDialog(() => slot = v ?? slot),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: kind,
                  decoration: const InputDecoration(labelText: 'النوع'),
                  items: [
                    for (final e in kinds.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value.$1)),
                  ],
                  onChanged: (v) => setDialog(() => kind = v ?? kind),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: title,
                  maxLength: 65,
                  decoration: const InputDecoration(labelText: 'العنوان'),
                ),
                TextField(
                  controller: body,
                  maxLines: 3,
                  maxLength: 220,
                  decoration: const InputDecoration(labelText: 'النص'),
                ),
                const Text(
                  'اكتب {name} ليظهر الاسم الأول للطالب.',
                  style: TextStyle(fontSize: 11, color: Eps.muted),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (title.text.trim().isEmpty || body.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(c, true);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    final row = {
      'slot': slot,
      'kind': kind,
      'title': title.text.trim(),
      'body': body.text.trim(),
    };
    title.dispose();
    body.dispose();
    if (saved != true) return;
    try {
      if (m == null) {
        await db.from('daily_push_messages').insert(row);
      } else {
        await db.from('daily_push_messages').update(row).eq('id', m['id']);
      }
      await load();
    } on Object catch (e) {
      say('تعذر الحفظ: ${friendlyApiError(e)}');
    }
  }

  Future<void> toggle(Map<String, dynamic> m, bool v) async {
    setState(() => m['active'] = v);
    try {
      await db
          .from('daily_push_messages')
          .update({'active': v})
          .eq('id', m['id']);
    } on Object catch (e) {
      setState(() => m['active'] = !v);
      say('تعذر الحفظ: ${friendlyApiError(e)}');
    }
  }

  Future<void> remove(Map<String, dynamic> m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف الرسالة؟'),
        content: Text('${m['title']}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Eps.red),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await db.from('daily_push_messages').delete().eq('id', m['id']);
      await load();
    } on Object catch (e) {
      say('تعذر الحذف: ${friendlyApiError(e)}');
    }
  }

  Widget _settings() => FlatCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: enabled,
          title: const Text(
            'الإرسال اليومي التلقائي',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          subtitle: Text(
            enabled ? 'مفعّل: رسالة صباحاً وأخرى مساءً' : 'متوقف',
            style: const TextStyle(fontSize: 11),
          ),
          onChanged: (v) {
            setState(() => enabled = v);
            saveSettings();
          },
        ),
        const Divider(),
        Row(
          children: [
            for (final isMorning in const [true, false])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: OutlinedButton.icon(
                    onPressed: () => pickTime(isMorning),
                    icon: Icon(
                      isMorning
                          ? Icons.wb_sunny_rounded
                          : Icons.nightlight_round,
                      color: isMorning ? Colors.orange : Eps.blue,
                    ),
                    label: Text(
                      '${isMorning ? 'الصباح' : 'المساء'} ${_hhmm(isMorning ? morning : evening)}',
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'التوقيت بتوقيت موريتانيا (GMT).',
          style: TextStyle(fontSize: 10, color: Eps.muted),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: audience,
          decoration: const InputDecoration(labelText: 'من يستقبل الرسائل'),
          items: const [
            DropdownMenuItem(value: 'students', child: Text('كل الطلاب')),
            DropdownMenuItem(
              value: 'subscribers',
              child: Text('الطلاب المشتركون فقط'),
            ),
            DropdownMenuItem(
              value: 'everyone',
              child: Text('كل مستخدمي التطبيق'),
            ),
          ],
          onChanged: (v) {
            setState(() => audience = v ?? audience);
            saveSettings();
          },
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final slot in const ['morning', 'evening'])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FilledButton.icon(
                    onPressed: sending.isEmpty ? () => sendNow(slot) : null,
                    icon: sending == slot
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded, size: 18),
                    label: Text('أرسل رسالة ${slots[slot]!.$1} الآن'),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _message(Map<String, dynamic> m) {
    final kind = kinds['${m['kind']}'] ?? kinds['motivation']!;
    final slot = slots['${m['slot']}'] ?? slots['any']!;
    final active = m['active'] != false;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Opacity(
        opacity: active ? 1 : 0.5,
        child: FlatCard(
          onTap: () => edit(m),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              EpsMark(icon: kind.$3, tone: kind.$2, size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${m['title']}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: Eps.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${m['body']}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Eps.muted,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        EpsBadge(kind.$1, tone: kind.$2),
                        EpsBadge(slot.$1, tone: EpsTone.gray, icon: slot.$2),
                        EpsBadge(
                          'أُرسلت ${m['sent_count'] ?? 0} مرة',
                          tone: EpsTone.gray,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                children: [
                  Switch(value: active, onChanged: (v) => toggle(m, v)),
                  IconButton(
                    tooltip: 'حذف',
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: Eps.red,
                    ),
                    onPressed: () => remove(m),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final groups = [
      for (final s in const ['morning', 'evening', 'any'])
        (s, messages.where((m) => m['slot'] == s).toList()),
    ];
    return Scaffold(
      backgroundColor: Eps.bg,
      floatingActionButton: error.isEmpty && !loading
          ? FloatingActionButton.extended(
              onPressed: () => edit(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('رسالة جديدة'),
            )
          : null,
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error.isNotEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(error, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: load,
                      child: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                children: [
                  _settings(),
                  const SizedBox(height: 14),
                  for (final (slot, list) in groups)
                    if (list.isNotEmpty) ...[
                      HomeSectionTitle(
                        'رسائل ${slots[slot]!.$1} (${list.length})',
                      ),
                      for (final m in list) _message(m),
                      const SizedBox(height: 6),
                    ],
                  if (log.isNotEmpty) ...[
                    const HomeSectionTitle('آخر الإرسالات'),
                    for (final l in log)
                      ListTile(
                        dense: true,
                        leading: Icon(
                          l['slot'] == 'morning'
                              ? Icons.wb_sunny_rounded
                              : Icons.nightlight_round,
                        ),
                        title: Text('${l['title']}'),
                        subtitle: Text(
                          '${'${l['sent_at']}'.replaceFirst('T', ' ').split('.').first}'
                          ' • ${l['recipients']} طالب'
                          '${l['manual'] == true ? ' • يدوي' : ''}',
                        ),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}
