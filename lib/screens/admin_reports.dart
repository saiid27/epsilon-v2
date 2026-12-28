part of '../main.dart';

// Admin reports: each subject with its subscribers, and the money in and out
// for any month or day.

DateTime? _rpDate(Object? v) => DateTime.tryParse('${v ?? ''}')?.toLocal();
int _rpInt(Object? v) => (v as num?)?.toInt() ?? int.tryParse('$v') ?? 0;
String _rpDay(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

const _rpMonths = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];
String _rpMonth(DateTime d) => '${_rpMonths[d.month - 1]} ${d.year}';

/// An accepted payment (a request the admin accepted, still running or ended)
/// is income; pending and rejected requests are not.
bool _rpAccepted(Object? status) => status == 'active' || status == 'expired';

/// Loads the rows both reports need. Receipts (large images) are left out.
class _RpData {
  _RpData(this.rows);

  final Map<String, List<Map<String, dynamic>>> rows;

  static Future<_RpData> load(SupabaseClient c) async {
    Future<List<Map<String, dynamic>>> get(Future<Object?> q) async {
      try {
        final v = await q;
        return v is List
            ? v.whereType<Map>().map(Map<String, dynamic>.from).toList()
            : <Map<String, dynamic>>[];
      } on Object {
        return <Map<String, dynamic>>[];
      }
    }

    const subCols =
        'id,request_ref,student_id,amount,status,starts_at,expires_at,reviewed_at,created_at';
    final r = await Future.wait([
      get(c.from('subjects').select('id,name').order('name')),
      get(
        c.from('users').select('id,name,phone,whatsapp').eq('role', 'student'),
      ),
      get(
        c
            .from('subject_subscriptions')
            .select('$subCols,subject_id,access,plan_code'),
      ),
      get(c.from('group_subscriptions').select('$subCols,group_id')),
      get(
        c
            .from('section_feature_subscriptions')
            .select('$subCols,course_id,feature'),
      ),
      get(c.from('chat_groups').select('id,name,subject_id')),
      get(c.from('courses').select('id,title')),
      get(c.from('center_payments').select()),
      get(c.from('center_students').select('id,name,phone')),
      get(c.from('expenses').select()),
    ]).timeout(const Duration(seconds: 45));
    return _RpData({
      'subjects': r[0],
      'students': r[1],
      'subs': r[2],
      'group_subs': r[3],
      'feature_subs': r[4],
      'groups': r[5],
      'courses': r[6],
      'center_payments': r[7],
      'center_students': r[8],
      'expenses': r[9],
    });
  }

  late final Map<String, Map<String, dynamic>> students = {
    for (final u in rows['students']!) '${u['id']}': u,
  };
  late final Map<String, String> subjects = {
    for (final s in rows['subjects']!) '${s['id']}': '${s['name'] ?? ''}',
  };

  /// Every accepted payment and center payment, newest first.
  late final List<_RpMoney> incomes = () {
    final list = <_RpMoney>[];
    final groups = {
      for (final g in rows['groups']!)
        '${g['id']}': '${g['name'] ?? ''}'.isNotEmpty
            ? '${g['name']}'
            : subjects['${g['subject_id']}'] ?? 'مجموعة',
    };
    final courses = {
      for (final c in rows['courses']!) '${c['id']}': '${c['title'] ?? ''}',
    };
    const features = {
      'pkg_groups': 'باقة المجموعات',
      'pkg_videos': 'باقة الاشتراك',
      'videos': 'الفيديوهات المسجلة',
      'live': 'البث المباشر',
      'assistant': 'مساعد Epsilon AI',
    };
    void add(
      String key,
      String kind,
      String Function(Map<String, dynamic>) item,
    ) {
      for (final s in rows[key]!) {
        if (!_rpAccepted(s['status'])) continue;
        // The day the admin accepted it; older rows without it use the start.
        final at =
            _rpDate(s['reviewed_at']) ??
            _rpDate(s['starts_at']) ??
            _rpDate(s['created_at']);
        if (at == null) continue;
        final who = students['${s['student_id']}'];
        list.add(
          _RpMoney(
            at: at,
            amount: _rpInt(s['amount']),
            kind: kind,
            item: item(s),
            name: '${who?['name'] ?? 'طالب'}',
            phone: '${who?['phone'] ?? ''}',
            ref: '${s['request_ref'] ?? ''}',
          ),
        );
      }
    }

    add('subs', 'مواد', (s) => subjects['${s['subject_id']}'] ?? 'مادة');
    add('group_subs', 'مجموعات', (s) => groups['${s['group_id']}'] ?? 'مجموعة');
    add(
      'feature_subs',
      'باقات',
      (s) =>
          '${features['${s['feature']}'] ?? s['feature']} · ${courses['${s['course_id']}'] ?? ''}',
    );
    final center = {for (final c in rows['center_students']!) '${c['id']}': c};
    for (final p in rows['center_payments']!) {
      final at = _rpDate(p['paid_at']) ?? _rpDate(p['created_at']);
      if (at == null) continue;
      final who = center['${p['student_id']}'];
      list.add(
        _RpMoney(
          at: at,
          amount: _rpInt(p['amount']),
          kind: 'حضوري',
          item: 'دفع حضوري',
          name: '${who?['name'] ?? ''}',
          phone: '${who?['phone'] ?? ''}',
          ref: '',
        ),
      );
    }
    list.sort((a, b) => b.at.compareTo(a.at));
    return list;
  }();

  late final List<_RpMoney> expenses = () {
    final list = <_RpMoney>[
      for (final e in rows['expenses']!)
        if (_rpDate(e['spent_at']) ?? _rpDate(e['created_at']) case final at?)
          _RpMoney(
            at: at,
            amount: _rpInt(e['amount']),
            kind: 'مصروف',
            item: '${e['label'] ?? ''}',
            name: '',
            phone: '',
            ref: '',
          ),
    ];
    list.sort((a, b) => b.at.compareTo(a.at));
    return list;
  }();
}

class _RpMoney {
  const _RpMoney({
    required this.at,
    required this.amount,
    required this.kind,
    required this.item,
    required this.name,
    required this.phone,
    required this.ref,
  });

  final DateTime at;
  final int amount;
  final String kind;
  final String item;
  final String name;
  final String phone;
  final String ref;
}

/// Shared loading / error frame for both report pages.
abstract class _RpState<T extends StatefulWidget> extends State<T> {
  _RpData? data;
  String? error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => reload());
  }

  Future<void> reload() async {
    setState(() => error = null);
    try {
      final d = await _RpData.load(LearnScope.read(context).repo.client);
      if (mounted) setState(() => data = d);
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    }
  }

  Widget body(_RpData d);

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(error!, style: const TextStyle(color: Eps.red)),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: reload,
              child: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      );
    }
    if (d == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(onRefresh: reload, child: body(d));
  }
}

Widget _rpCard(Widget child, {EdgeInsets? padding}) => Container(
  margin: const EdgeInsets.only(bottom: 12),
  padding: padding ?? const EdgeInsets.all(14),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(Eps.radius),
    boxShadow: Eps.cardShadow,
  ),
  child: child,
);

Widget _rpStat(String label, String value, Color color) => Expanded(
  child: Container(
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Eps.muted)),
        const SizedBox(height: 4),
        FittedBox(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
        ),
      ],
    ),
  ),
);

// ---------------------------------------------------------------------------
// Subjects and their subscribers

class AdminSubjectsReport extends StatefulWidget {
  const AdminSubjectsReport({super.key});

  @override
  State<AdminSubjectsReport> createState() => _AdminSubjectsReportState();
}

class _AdminSubjectsReportState extends _RpState<AdminSubjectsReport> {
  @override
  Widget body(_RpData d) {
    final now = DateTime.now();
    final bySubject = <String, List<Map<String, dynamic>>>{};
    for (final s in d.rows['subs']!) {
      if (!_rpAccepted(s['status'])) continue;
      (bySubject['${s['subject_id']}'] ??= []).add(s);
    }
    bool running(Map<String, dynamic> s) {
      final exp = _rpDate(s['expires_at']);
      return s['status'] == 'active' && (exp == null || exp.isAfter(now));
    }

    int people(List<Map<String, dynamic>> l, {bool onlyRunning = false}) => {
      for (final s in l)
        if (!onlyRunning || running(s)) '${s['student_id']}',
    }.length;

    final subjects = [...d.rows['subjects']!]
      ..sort(
        (a, b) => people(bySubject['${b['id']}'] ?? const [], onlyRunning: true)
            .compareTo(
              people(bySubject['${a['id']}'] ?? const [], onlyRunning: true),
            ),
      );
    final totalNow = {
      for (final l in bySubject.values)
        for (final s in l)
          if (running(s)) '${s['student_id']}',
    }.length;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _rpCard(
          Row(
            children: [
              _rpStat('عدد المواد', '${subjects.length}', Eps.blue),
              const SizedBox(width: 8),
              _rpStat(
                'طلاب مشتركون الآن',
                '$totalNow',
                const Color(0xFF16A34A),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: Text(
            'اضغط على مادة لترى المشتركين فيها',
            style: TextStyle(fontSize: 12, color: Eps.muted),
          ),
        ),
        for (final s in subjects)
          Builder(
            builder: (context) {
              final list = bySubject['${s['id']}'] ?? const [];
              final now = people(list, onlyRunning: true);
              final ever = people(list);
              final income = list.fold<int>(
                0,
                (t, r) => t + _rpInt(r['amount']),
              );
              return _rpCard(
                InkWell(
                  onTap: () => pushPage(
                    context,
                    _SubjectSubscribersPage(
                      title: '${s['name'] ?? 'مادة'}',
                      rows: list,
                      data: d,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Eps.blueSoft,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          '$now',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: Eps.blue,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${s['name'] ?? ''}',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: Eps.ink,
                              ),
                            ),
                            Text(
                              '$now مشترك الآن · $ever منذ البداية · MRU ${formatMru(income)}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Eps.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_left_rounded, color: Eps.muted),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _SubjectSubscribersPage extends StatefulWidget {
  const _SubjectSubscribersPage({
    required this.title,
    required this.rows,
    required this.data,
  });

  final String title;
  final List<Map<String, dynamic>> rows;
  final _RpData data;

  @override
  State<_SubjectSubscribersPage> createState() =>
      _SubjectSubscribersPageState();
}

class _SubjectSubscribersPageState extends State<_SubjectSubscribersPage> {
  String query = '';
  bool onlyRunning = true;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    bool running(Map<String, dynamic> s) {
      final exp = _rpDate(s['expires_at']);
      return s['status'] == 'active' && (exp == null || exp.isAfter(now));
    }

    final q = query.trim().toLowerCase();
    final list =
        [
            for (final s in widget.rows)
              if (!onlyRunning || running(s)) s,
          ].where((s) {
            if (q.isEmpty) return true;
            final u = widget.data.students['${s['student_id']}'];
            return '${u?['name'] ?? ''} ${u?['phone'] ?? ''}'
                .toLowerCase()
                .contains(q);
          }).toList()
          ..sort(
            (a, b) => (_rpDate(b['starts_at']) ?? DateTime(2000)).compareTo(
              _rpDate(a['starts_at']) ?? DateTime(2000),
            ),
          );

    return EpsPage(
      title: '${widget.title} (${list.length})',
      children: [
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search_rounded),
            hintText: 'ابحث بالاسم أو الهاتف',
          ),
          onChanged: (v) => setState(() => query = v),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('المشتركون الآن'),
              selected: onlyRunning,
              onSelected: (_) => setState(() => onlyRunning = true),
            ),
            ChoiceChip(
              label: const Text('الكل (مع المنتهية)'),
              selected: !onlyRunning,
              onSelected: (_) => setState(() => onlyRunning = false),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: Text(
                'لا يوجد مشتركون',
                style: TextStyle(color: Eps.muted),
              ),
            ),
          ),
        for (final s in list)
          Builder(
            builder: (context) {
              final u = widget.data.students['${s['student_id']}'];
              final on = running(s);
              final start =
                  _rpDate(s['starts_at']) ?? _rpDate(s['reviewed_at']);
              final end = _rpDate(s['expires_at']);
              final groupOnly = '${s['access'] ?? ''}' == 'groups';
              return _rpCard(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${u?['name'] ?? 'طالب'}',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: Eps.ink,
                            ),
                          ),
                        ),
                        EpsBadge(
                          on ? 'نشط' : 'منتهٍ',
                          tone: on ? EpsTone.green : EpsTone.red,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        '📞 ${u?['phone'] ?? ''}',
                        if ('${u?['whatsapp'] ?? ''}'.isNotEmpty)
                          'واتساب ${u?['whatsapp']}',
                      ].join(' · '),
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(fontSize: 12, color: Eps.ink),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        'بدأ ${start == null ? '—' : _rpDay(start)}',
                        'ينتهي ${end == null ? '—' : _rpDay(end)}',
                        'MRU ${formatMru(_rpInt(s['amount']))}',
                        groupOnly ? 'المجموعة فقط' : 'اشتراك كامل',
                        if ('${s['request_ref'] ?? ''}'.isNotEmpty)
                          '${s['request_ref']}',
                      ].join(' · '),
                      style: const TextStyle(fontSize: 11, color: Eps.muted),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Money in and out, by month or by day

class AdminFinanceReport extends StatefulWidget {
  const AdminFinanceReport({super.key});

  @override
  State<AdminFinanceReport> createState() => _AdminFinanceReportState();
}

class _AdminFinanceReportState extends _RpState<AdminFinanceReport> {
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);

  /// A single day inside [month], or null for the whole month.
  DateTime? day;
  String query = '';

  bool _inPeriod(DateTime t) {
    if (day != null) {
      return t.year == day!.year && t.month == day!.month && t.day == day!.day;
    }
    return t.year == month.year && t.month == month.month;
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate:
          day ??
          (month.month == now.month && month.year == now.year ? now : month),
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: 'اختر اليوم',
    );
    if (picked != null) {
      setState(() {
        day = picked;
        month = DateTime(picked.year, picked.month);
      });
    }
  }

  @override
  Widget body(_RpData d) {
    final ins = d.incomes.where((m) => _inPeriod(m.at)).toList();
    final outs = d.expenses.where((m) => _inPeriod(m.at)).toList();
    final totalIn = ins.fold<int>(0, (t, m) => t + m.amount);
    final totalOut = outs.fold<int>(0, (t, m) => t + m.amount);

    final byKind = <String, int>{};
    final bySubject = <String, int>{};
    for (final m in ins) {
      byKind[m.kind] = (byKind[m.kind] ?? 0) + m.amount;
      bySubject[m.item] = (bySubject[m.item] ?? 0) + m.amount;
    }
    final subjectRows = bySubject.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    // Each day of the month that had money.
    final days = <int, (int, int)>{};
    if (day == null) {
      for (final m in d.incomes) {
        if (m.at.year == month.year && m.at.month == month.month) {
          final v = days[m.at.day] ?? (0, 0);
          days[m.at.day] = (v.$1 + m.amount, v.$2);
        }
      }
      for (final m in d.expenses) {
        if (m.at.year == month.year && m.at.month == month.month) {
          final v = days[m.at.day] ?? (0, 0);
          days[m.at.day] = (v.$1, v.$2 + m.amount);
        }
      }
    }
    final dayKeys = days.keys.toList()..sort((a, b) => b.compareTo(a));

    // The last 12 months.
    final now = DateTime.now();
    final months = [
      for (var i = 0; i < 12; i++) DateTime(now.year, now.month - i),
    ];
    int sumMonth(List<_RpMoney> l, DateTime m) => l
        .where((x) => x.at.year == m.year && x.at.month == m.month)
        .fold(0, (t, x) => t + x.amount);

    final q = query.trim().toLowerCase();
    final entries =
        [
            for (final m in ins) (m, true),
            for (final m in outs) (m, false),
          ].where((e) {
            if (q.isEmpty) return true;
            return '${e.$1.name} ${e.$1.phone} ${e.$1.item} ${e.$1.ref}'
                .toLowerCase()
                .contains(q);
          }).toList()
          ..sort((a, b) => b.$1.at.compareTo(a.$1.at));

    final period = day == null ? _rpMonth(month) : _rpDay(day!);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Period picker.
        _rpCard(
          Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'الشهر السابق',
                    onPressed: () => setState(() {
                      month = DateTime(month.year, month.month - 1);
                      day = null;
                    }),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                  Expanded(
                    child: Text(
                      period,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Eps.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'الشهر التالي',
                    onPressed: () => setState(() {
                      month = DateTime(month.year, month.month + 1);
                      day = null;
                    }),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _pickDay,
                    icon: const Icon(Icons.event_rounded, size: 18),
                    label: const Text('اختر يوماً'),
                  ),
                  if (day != null)
                    OutlinedButton.icon(
                      onPressed: () => setState(() => day = null),
                      icon: const Icon(Icons.calendar_month_rounded, size: 18),
                      label: Text('كل ${_rpMonth(month)}'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => setState(() {
                      final n = DateTime.now();
                      month = DateTime(n.year, n.month);
                      day = DateTime(n.year, n.month, n.day);
                    }),
                    icon: const Icon(Icons.today_rounded, size: 18),
                    label: const Text('اليوم'),
                  ),
                  OutlinedButton.icon(
                    onPressed: reload,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('تحديث'),
                  ),
                ],
              ),
            ],
          ),
        ),
        // Totals.
        _rpCard(
          Column(
            children: [
              Row(
                children: [
                  _rpStat(
                    'المداخيل',
                    'MRU ${formatMru(totalIn)}',
                    const Color(0xFF16A34A),
                  ),
                  const SizedBox(width: 8),
                  _rpStat('المصاريف', 'MRU ${formatMru(totalOut)}', Eps.red),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _rpStat(
                    'الصافي',
                    'MRU ${formatMru(totalIn - totalOut)}',
                    Eps.blue,
                  ),
                  const SizedBox(width: 8),
                  _rpStat(
                    'عدد الدفعات',
                    '${ins.length}',
                    const Color(0xFF7C3AED),
                  ),
                ],
              ),
              if (byKind.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in byKind.entries)
                      Chip(
                        label: Text(
                          '${e.key}: MRU ${formatMru(e.value)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        // Income per subject / item.
        if (subjectRows.isNotEmpty)
          _rpCard(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'المداخيل حسب المادة — $period',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                for (final e in subjectRows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            e.key,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        Text(
                          'MRU ${formatMru(e.value)}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF16A34A),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        // Days of the month.
        if (day == null && dayKeys.isNotEmpty)
          _rpCard(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'أيام ${_rpMonth(month)} (اضغط على يوم لتفاصيله)',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                for (final k in dayKeys)
                  InkWell(
                    onTap: () => setState(
                      () => day = DateTime(month.year, month.month, k),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 92,
                            child: Text(
                              _rpDay(DateTime(month.year, month.month, k)),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Eps.ink,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              '+ ${formatMru(days[k]!.$1)}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF16A34A),
                              ),
                            ),
                          ),
                          if (days[k]!.$2 > 0)
                            Text(
                              '− ${formatMru(days[k]!.$2)}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: Eps.red,
                              ),
                            ),
                          const Icon(
                            Icons.chevron_left_rounded,
                            size: 18,
                            color: Eps.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        // Every payment and expense of the period.
        _rpCard(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'العمليات — $period (${entries.length})',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: 'ابحث بالاسم أو الهاتف أو المادة أو رقم الطلب',
                ),
                onChanged: (v) => setState(() => query = v),
              ),
              const SizedBox(height: 8),
              if (entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(
                    child: Text(
                      'لا توجد عمليات',
                      style: TextStyle(color: Eps.muted),
                    ),
                  ),
                ),
              for (final (m, isIn) in entries)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: Color(0xFFEEF2F7)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isIn
                                  ? '${m.name.isEmpty ? 'طالب' : m.name} — ${m.item}'
                                  : 'مصروف — ${m.item}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              [
                                _rpDay(m.at),
                                '${m.at.hour.toString().padLeft(2, '0')}:${m.at.minute.toString().padLeft(2, '0')}',
                                if (m.phone.isNotEmpty) m.phone,
                                if (isIn) m.kind,
                                if (m.ref.isNotEmpty) m.ref,
                              ].join(' · '),
                              style: const TextStyle(
                                fontSize: 11,
                                color: Eps.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${isIn ? '+' : '−'} ${formatMru(m.amount)}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          color: isIn ? const Color(0xFF16A34A) : Eps.red,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        // The last 12 months.
        _rpCard(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'آخر 12 شهراً (اضغط على شهر لتفاصيله)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 6),
              const Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Text(
                      'الشهر',
                      style: TextStyle(fontSize: 11, color: Eps.muted),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      'المداخيل',
                      style: TextStyle(fontSize: 11, color: Eps.muted),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      'المصاريف',
                      style: TextStyle(fontSize: 11, color: Eps.muted),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      'الصافي',
                      style: TextStyle(fontSize: 11, color: Eps.muted),
                    ),
                  ),
                ],
              ),
              for (final m in months)
                InkWell(
                  onTap: () => setState(() {
                    month = m;
                    day = null;
                  }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    color: m == month && day == null ? Eps.blueSoft : null,
                    child: Builder(
                      builder: (_) {
                        final i = sumMonth(d.incomes, m);
                        final o = sumMonth(d.expenses, m);
                        return Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Text(
                                _rpMonth(m),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text(
                                formatMru(i),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF16A34A),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text(
                                formatMru(o),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Eps.red,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Text(
                                formatMru(i - o),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Eps.blue,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
        const Text(
          'تُحسب المداخيل من كل طلب دفع مقبول (نشط أو منتهٍ) بتاريخ قبوله، ومن الدفعات الحضورية. الطلبات المعلّقة والمرفوضة لا تُحسب.',
          style: TextStyle(fontSize: 11, color: Eps.muted, height: 1.6),
        ),
      ],
    );
  }
}
