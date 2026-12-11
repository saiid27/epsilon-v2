part of '../main.dart';

/// One paid access of a student, from any of the subscription tables.
class _SubItem {
  _SubItem({
    required this.table,
    required this.id,
    required this.label,
    required this.isVideo,
    required this.expiresAt,
    required this.active,
    this.startsAt,
    this.status = 'active',
  });

  final DateTime? startsAt;
  final String status;

  /// The table the row lives in, so renewing updates the right one.
  final String table;
  final String id;
  final String label;

  /// Videos are yearly, groups monthly.
  final bool isVideo;
  final DateTime? expiresAt;
  final bool active;

  int get renewMonths => isVideo ? 12 : 1;

  bool get expired =>
      !active || (expiresAt != null && expiresAt!.isBefore(DateTime.now()));

  int? get daysLeft => expiresAt == null
      ? null
      : expiresAt!.difference(DateTime.now()).inHours ~/ 24;

  bool get endingSoon => !expired && (daysLeft ?? 999) <= 7;
}

class _Subscriber {
  _Subscriber(this.id, this.name, this.phone, this.whatsapp);

  final String id;
  final String name;
  final String phone;
  final String whatsapp;
  final List<_SubItem> items = [];

  List<_SubItem> get videos => items.where((i) => i.isVideo).toList();
  List<_SubItem> get groups => items.where((i) => !i.isVideo).toList();
}

/// The admin's list of subscribers: videos (yearly), groups (monthly) and
/// students with both, with renewal and payment reminders.
class AdminSubscribersPage extends StatefulWidget {
  const AdminSubscribersPage({super.key});

  @override
  State<AdminSubscribersPage> createState() => _AdminSubscribersPageState();
}

class _AdminSubscribersPageState extends State<AdminSubscribersPage> {
  List<_Subscriber>? subscribers;
  int pendingRequests = 0;
  String? error;
  String query = '';

  /// 'all', 'soon' (ends within 7 days) or 'expired'.
  String filter = 'all';

  LearnRepository get repo => LearnScope.read(context).repo;

  @override
  void initState() {
    super.initState();
    load();
  }

  List<Map<String, dynamic>> _rows(Object? v) => v is List
      ? v.whereType<Map>().map(Map<String, dynamic>.from).toList()
      : <Map<String, dynamic>>[];

  Future<List<Map<String, dynamic>>> _safe(Future<Object?> q) async {
    try {
      return _rows(await q);
    } on Object {
      return [];
    }
  }

  Future<void> load() async {
    setState(() => error = null);
    try {
      final c = repo.client;
      final r = await Future.wait([
        _safe(c.from('users').select().eq('role', 'student')),
        _safe(c.from('subject_subscriptions').select()),
        _safe(c.from('section_feature_subscriptions').select()),
        _safe(c.from('group_subscriptions').select()),
        _safe(c.from('subjects').select('id,name')),
        _safe(c.from('courses').select('id,title')),
        _safe(c.from('chat_groups').select('id,name')),
      ]).timeout(const Duration(seconds: 45));
      final subjects = {for (final s in r[4]) '${s['id']}': '${s['name']}'};
      final courses = {for (final s in r[5]) '${s['id']}': '${s['title']}'};
      final groups = {for (final s in r[6]) '${s['id']}': '${s['name']}'};
      final people = <String, _Subscriber>{
        for (final u in r[0])
          '${u['id']}': _Subscriber(
            '${u['id']}',
            '${u['name'] ?? ''}',
            '${u['phone'] ?? ''}',
            '${u['whatsapp'] ?? ''}',
          ),
      };
      var pending = 0;

      void add(String studentId, _SubItem item) =>
          people[studentId]?.items.add(item);

      bool counted(String status) {
        if (status == 'pending') pending++;
        return status == 'active' || status == 'expired';
      }

      for (final s in r[1]) {
        final status = '${s['status'] ?? ''}';
        if (!counted(status)) continue;
        final subject = subjects['${s['subject_id']}'] ?? 'مادة';
        final groupOnly = '${s['access'] ?? ''}' == 'groups';
        add(
          '${s['student_id']}',
          _SubItem(
            table: 'subject_subscriptions',
            id: '${s['id']}',
            label: groupOnly ? 'مجموعة $subject' : subject,
            isVideo: !groupOnly,
            expiresAt: DateTime.tryParse('${s['expires_at'] ?? ''}'),
            startsAt: DateTime.tryParse('${s['starts_at'] ?? ''}'),
            status: status,
            active: status == 'active',
          ),
        );
      }
      for (final s in r[2]) {
        final status = '${s['status'] ?? ''}';
        if (!counted(status)) continue;
        final feature = '${s['feature'] ?? ''}';
        final isVideo = feature == 'videos' || feature == 'pkg_videos';
        final isGroup = feature == 'groups' || feature == 'pkg_groups';
        if (!isVideo && !isGroup) continue;
        final course = courses['${s['course_id']}'] ?? 'القسم';
        add(
          '${s['student_id']}',
          _SubItem(
            table: 'section_feature_subscriptions',
            id: '${s['id']}',
            label: isVideo ? 'فيديوهات $course' : 'مجموعات $course',
            isVideo: isVideo,
            expiresAt: DateTime.tryParse('${s['expires_at'] ?? ''}'),
            startsAt: DateTime.tryParse('${s['starts_at'] ?? ''}'),
            status: status,
            active: status == 'active',
          ),
        );
      }
      for (final s in r[3]) {
        final status = '${s['status'] ?? ''}';
        if (!counted(status)) continue;
        add(
          '${s['student_id']}',
          _SubItem(
            table: 'group_subscriptions',
            id: '${s['id']}',
            label: groups['${s['group_id']}'] ?? 'مجموعة',
            isVideo: false,
            expiresAt: DateTime.tryParse('${s['expires_at'] ?? ''}'),
            startsAt: DateTime.tryParse('${s['starts_at'] ?? ''}'),
            status: status,
            active: status == 'active',
          ),
        );
      }
      final list = people.values.where((p) => p.items.isNotEmpty).toList();
      // The ones that end first (or already ended) come first.
      DateTime firstEnd(_Subscriber p) => p.items
          .map((i) => i.expiresAt ?? DateTime(2100))
          .reduce((a, b) => a.isBefore(b) ? a : b);
      list.sort((a, b) => firstEnd(a).compareTo(firstEnd(b)));
      if (!mounted) return;
      setState(() {
        subscribers = list;
        pendingRequests = pending;
      });
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    }
  }

  String dateText(DateTime d) {
    final l = d.toLocal();
    return '${l.year}/${l.month.toString().padLeft(2, '0')}/'
        '${l.day.toString().padLeft(2, '0')}';
  }

  /// Extends one access by its period (a year for videos, a month for
  /// groups), from its end date if it has not ended yet, otherwise from now.
  Future<void> renew(_Subscriber p, List<_SubItem> items) async {
    if (items.isEmpty) return;
    final names = items.map((i) => '• ${i.label} (${_period(i)})').join('\n');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('تجديد اشتراك ${p.name}'),
        content: Text(
          '$names\n\nتأكد أن الطالب دفع قبل التجديد.',
          style: const TextStyle(height: 1.7),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('تجديد'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final now = DateTime.now();
      for (final i in items) {
        final base = i.expiresAt != null && i.expiresAt!.isAfter(now)
            ? i.expiresAt!.toLocal()
            : now;
        final until = DateTime(
          base.year,
          base.month + i.renewMonths,
          base.day,
          base.hour,
          base.minute,
        );
        await repo.client
            .from(i.table)
            .update({
              'status': 'active',
              'expires_at': until.toUtc().toIso8601String(),
              'reviewed_at': now.toUtc().toIso8601String(),
            })
            .eq('id', i.id);
      }
      messenger.showSnackBar(
        SnackBar(content: Text('تم تجديد اشتراك ${p.name}')),
      );
      await load();
    } on Object catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('تعذر التجديد: ${friendlyApiError(e)}')),
      );
    }
  }

  String _period(_SubItem i) => i.isVideo ? 'سنة' : 'شهر';

  /// Opens WhatsApp with a ready payment reminder for the student.
  Future<void> remind(_Subscriber p) async {
    var digits = (p.whatsapp.isNotEmpty ? p.whatsapp : p.phone).replaceAll(
      RegExp(r'\D'),
      '',
    );
    if (digits.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('لا يوجد رقم لهذا الطالب')));
      return;
    }
    if (digits.length == 8) digits = '222$digits';
    final ending = p.items.where((i) => i.expired || i.endingSoon).toList();
    final lines = (ending.isEmpty ? p.items : ending)
        .map(
          (i) => i.expired
              ? '- ${i.label}: انتهى'
              : '- ${i.label}: ينتهي في ${dateText(i.expiresAt!)}',
        )
        .join('\n');
    final text =
        'السلام عليكم ${p.name}،\nنذكّرك بتجديد اشتراكك في إبسيلون:\n$lines\n'
        'أرسل إيصال الدفع من التطبيق أو هنا ليتم التجديد. شكراً لك.';
    await launchUrl(
      Uri.parse('https://wa.me/$digits?text=${Uri.encodeComponent(text)}'),
      mode: LaunchMode.externalApplication,
    );
  }

  bool matches(_Subscriber p, List<_SubItem> items) {
    final q = query.trim();
    if (q.isNotEmpty && !p.name.contains(q) && !p.phone.contains(q)) {
      return false;
    }
    return switch (filter) {
      'soon' => items.any((i) => i.endingSoon),
      'expired' => items.any((i) => i.expired),
      _ => true,
    };
  }

  Widget itemLine(_SubItem i) {
    final days = i.daysLeft;
    final (text, color) = i.expired
        ? ('منتهي', Eps.red)
        : days == null
        ? ('بدون تاريخ انتهاء', Eps.green)
        : (
            '${i.startsAt == null ? '' : 'من ${dateText(i.startsAt!)} '}'
                'إلى ${dateText(i.expiresAt!)} • باقي $days يوم',
            i.endingSoon ? Eps.orangeInk : Eps.green,
          );
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(
            i.isVideo ? Icons.play_circle_outline : Icons.forum_outlined,
            size: 16,
            color: Eps.muted,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '${i.label} (${i.isVideo ? 'سنوي' : 'شهري'})',
              style: const TextStyle(fontSize: 12, color: Eps.ink),
            ),
          ),
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          IconButton(
            tooltip: 'تعديل التواريخ والحالة',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.edit_calendar_rounded, size: 18),
            onPressed: () async {
              final saved = await editSubscriptionDialog(
                context,
                table: i.table,
                id: i.id,
                title: i.label,
                startsAt: i.startsAt,
                expiresAt: i.expiresAt,
                status: i.status,
                defaultMonths: i.renewMonths,
              );
              if (saved != null) await load();
            },
          ),
        ],
      ),
    );
  }

  Widget card(_Subscriber p, List<_SubItem> items) {
    final needsRenew = items.where((i) => i.expired || i.endingSoon).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: needsRenew.isEmpty ? Eps.line : const Color(0xFFF8C77E),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: Eps.blueSoft,
                child: Text(
                  p.name.isEmpty ? '?' : p.name.characters.first,
                  style: const TextStyle(
                    color: Eps.blue,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name.isEmpty ? 'طالب' : p.name,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Eps.ink,
                      ),
                    ),
                    Text(
                      p.phone,
                      style: const TextStyle(fontSize: 11, color: Eps.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final i in items) itemLine(i),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () =>
                    renew(p, needsRenew.isEmpty ? items : needsRenew),
                icon: const Icon(Icons.autorenew_rounded, size: 18),
                label: Text(
                  needsRenew.isEmpty ? 'تجديد الاشتراك' : 'تجديد المنتهي',
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => remind(p),
                icon: const Icon(Icons.chat_rounded, size: 18),
                label: const Text('تذكير بالدفع (واتساب)'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: Eps.red),
                onPressed: () => endStudentSession(
                  context,
                  p.id,
                  p.name.isEmpty ? 'الطالب' : p.name,
                ),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text('تسجيل خروج من الجلسة'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget tab(List<_SubItem> Function(_Subscriber) pick, {bool both = false}) {
    final all = subscribers ?? [];
    final list = [
      for (final p in all)
        if ((both
                ? p.videos.isNotEmpty && p.groups.isNotEmpty
                : pick(p).isNotEmpty) &&
            matches(p, pick(p)))
          p,
    ];
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Text(
            '${list.length} طالب',
            style: const TextStyle(fontSize: 12, color: Eps.muted),
          ),
          const SizedBox(height: 8),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(30),
              child: Center(
                child: Text(
                  'لا يوجد طلاب هنا.',
                  style: TextStyle(color: Eps.muted),
                ),
              ),
            ),
          for (final p in list) card(p, pick(p)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = subscribers;
    return Scaffold(
      backgroundColor: Eps.bg,
      body: error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(error!, style: const TextStyle(color: Eps.red)),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: load,
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            )
          : all == null
          ? const Center(child: EpsLogoLoader())
          : DefaultTabController(
              length: 3,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (pendingRequests > 0)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Eps.orangeSoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.pending_actions_rounded,
                                  color: Color(0xFFD78500),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '$pendingRequests طلب دفع بانتظار المراجعة',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF986000),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => pushPage(
                                    context,
                                    const AdminPaymentRequests(),
                                  ),
                                  child: const Text('مراجعة الطلبات'),
                                ),
                              ],
                            ),
                          ),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                decoration: const InputDecoration(
                                  isDense: true,
                                  prefixIcon: Icon(Icons.search_rounded),
                                  hintText: 'بحث بالاسم أو الرقم',
                                ),
                                onChanged: (v) => setState(() => query = v),
                              ),
                            ),
                            IconButton(
                              tooltip: 'تحديث',
                              onPressed: load,
                              icon: const Icon(Icons.refresh_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final f in const [
                              ('all', 'الكل'),
                              ('soon', 'ينتهي خلال 7 أيام'),
                              ('expired', 'منتهي'),
                            ])
                              ChoiceChip(
                                label: Text(f.$2),
                                selected: filter == f.$1,
                                onSelected: (_) =>
                                    setState(() => filter = f.$1),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  TabBar(
                    labelColor: Eps.blue,
                    unselectedLabelColor: Eps.muted,
                    indicatorColor: Eps.blue,
                    tabs: [
                      Tab(
                        text:
                            'الفيديوهات (سنوي) ${all.where((p) => p.videos.isNotEmpty).length}',
                      ),
                      Tab(
                        text:
                            'المجموعات (شهري) ${all.where((p) => p.groups.isNotEmpty).length}',
                      ),
                      Tab(
                        text:
                            'الاثنان معاً ${all.where((p) => p.videos.isNotEmpty && p.groups.isNotEmpty).length}',
                      ),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        tab((p) => p.videos),
                        tab((p) => p.groups),
                        tab((p) => p.items, both: true),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

String _ymd(DateTime d) {
  final l = d.toLocal();
  return '${l.year}-${l.month.toString().padLeft(2, '0')}-'
      '${l.day.toString().padLeft(2, '0')}';
}

/// The admin edits one subscription: its start, its end and its status.
/// Returns the saved values, or null when cancelled.
Future<Map<String, dynamic>?> editSubscriptionDialog(
  BuildContext context, {
  required String table,
  required String id,
  required String title,
  DateTime? startsAt,
  DateTime? expiresAt,
  required String status,
  int defaultMonths = 12,
}) async {
  var start = (startsAt ?? DateTime.now()).toLocal();
  var end =
      (expiresAt ??
              DateTime(start.year, start.month + defaultMonths, start.day))
          .toLocal();
  var state = status.isEmpty ? 'active' : status;
  String error = '';
  final result = await showDialog<Map<String, dynamic>>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setDialog) {
        Future<void> pick(bool isStart) async {
          final picked = await showDatePicker(
            context: c,
            initialDate: isStart ? start : end,
            firstDate: DateTime(2020),
            lastDate: DateTime(2040),
          );
          if (picked == null) return;
          setDialog(() {
            if (isStart) {
              start = picked;
            } else {
              end = picked;
            }
            error = '';
          });
        }

        void addFromStart(int months) => setDialog(() {
          end = DateTime(start.year, start.month + months, start.day);
          error = '';
        });

        Widget dateRow(String label, DateTime d, bool isStart) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            isStart ? Icons.play_arrow_rounded : Icons.stop_rounded,
            color: Eps.blue,
          ),
          title: Text(label),
          subtitle: Text(_ymd(d)),
          trailing: const Icon(Icons.edit_calendar_rounded),
          onTap: () => pick(isStart),
        );

        return AlertDialog(
          title: Text('تعديل الاشتراك: $title'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                dateRow('تاريخ البدء', start, true),
                dateRow('تاريخ الانتهاء', end, false),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final m in const [
                      (1, 'شهر'),
                      (3, '3 أشهر'),
                      (6, '6 أشهر'),
                      (12, 'سنة'),
                    ])
                      ActionChip(
                        label: Text('${m.$2} من البدء'),
                        onPressed: () => addFromStart(m.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: state,
                  decoration: const InputDecoration(labelText: 'الحالة'),
                  items: const [
                    DropdownMenuItem(value: 'active', child: Text('نشط')),
                    DropdownMenuItem(value: 'expired', child: Text('منتهٍ')),
                    DropdownMenuItem(
                      value: 'pending',
                      child: Text('بانتظار المراجعة'),
                    ),
                    DropdownMenuItem(value: 'rejected', child: Text('مرفوض')),
                  ],
                  onChanged: (v) => setDialog(() => state = v ?? state),
                ),
                if (error.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(error, style: const TextStyle(color: Eps.red)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (!end.isAfter(start)) {
                  setDialog(
                    () => error = 'تاريخ الانتهاء يجب أن يكون بعد تاريخ البدء.',
                  );
                  return;
                }
                Navigator.pop(c, {
                  'status': state,
                  'starts_at': DateTime(
                    start.year,
                    start.month,
                    start.day,
                  ).toUtc().toIso8601String(),
                  'expires_at': DateTime(
                    end.year,
                    end.month,
                    end.day,
                    23,
                    59,
                  ).toUtc().toIso8601String(),
                });
              },
              child: const Text('حفظ'),
            ),
          ],
        );
      },
    ),
  );
  if (result == null || !context.mounted) return null;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await LearnScope.read(
      context,
    ).repo.client.from(table).update(result).eq('id', id);
    messenger.showSnackBar(const SnackBar(content: Text('تم حفظ الاشتراك')));
    return result;
  } on Object catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('تعذر الحفظ: ${friendlyApiError(e)}')),
    );
    return null;
  }
}
