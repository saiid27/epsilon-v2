part of '../main.dart';

// Admin overview: students (remote / at the center / late) as ring cards and
// a donut, and the daily money in and out.

const _ovPurple = Color(0xFF8B5CF6);
const _ovTeal = Color(0xFF14B8C4);
const _ovOrange = Color(0xFFF97316);
const _ovRed = Color(0xFFEF4444);
const _ovGreen = Color(0xFF22C55E);

DateTime? _ovDate(Object? v) => DateTime.tryParse('${v ?? ''}')?.toLocal();
int _ovInt(Object? v) => (v as num?)?.toInt() ?? int.tryParse('$v') ?? 0;
String _ovDay(DateTime d) => '${d.day}/${d.month}';

class _OvStudent {
  _OvStudent({
    required this.id,
    required this.name,
    required this.phone,
    required this.remote,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String phone;
  final bool remote;
  final DateTime? createdAt;
  bool late = false;
  String lateNote = '';
}

class _OvMoney {
  const _OvMoney(this.at, this.amount, this.label);
  final DateTime at;
  final int amount;
  final String label;
}

/// Everything the overview shows, computed from the admin's loaded rows.
class _OvData {
  _OvData(this.rows) {
    final now = DateTime.now();
    final subjects = {
      for (final s in rows('subjects')) '${s['id']}': '${s['name']}',
    };
    final groups = {
      for (final g in rows('groups'))
        '${g['id']}': '${g['name'] ?? ''}'.isNotEmpty
            ? '${g['name']}'
            : subjects['${g['subject_id']}'] ?? 'مجموعة',
    };

    // Remote students: accounts in the app.
    for (final u in rows('students')) {
      remote.add(
        _OvStudent(
          id: '${u['id']}',
          name: '${u['name'] ?? ''}',
          phone: '${u['phone'] ?? ''}',
          remote: true,
          createdAt: _ovDate(u['created_at']),
        ),
      );
    }
    // A remote student is late when a paid access ran out and none is running.
    final running = <String>{};
    final ended = <String, DateTime>{};
    void track(Map<String, dynamic> s) {
      if (s['status'] != 'active') return;
      final id = '${s['student_id']}';
      final exp = _ovDate(s['expires_at']);
      if (exp == null || exp.isAfter(now)) {
        running.add(id);
      } else if (ended[id] == null || exp.isAfter(ended[id]!)) {
        ended[id] = exp;
      }
    }

    for (final key in ['subs', 'group_subs', 'feature_subs']) {
      rows(key).forEach(track);
    }
    for (final s in remote) {
      final exp = ended[s.id];
      if (exp != null && !running.contains(s.id)) {
        s.late = true;
        s.lateNote = 'انتهى اشتراكه في ${_ovDay(exp)}';
      }
    }

    // Students registered at the center, with what they still owe.
    final paymentsOf = <String, List<Map<String, dynamic>>>{};
    for (final p in rows('center_payments')) {
      (paymentsOf['${p['student_id']}'] ??= []).add(p);
    }
    for (final c in rows('center_students')) {
      final s = _OvStudent(
        id: '${c['id']}',
        name: '${c['name'] ?? ''}',
        phone: '${c['phone'] ?? ''}',
        remote: false,
        createdAt: _ovDate(c['created_at']),
      );
      final pays = paymentsOf[s.id] ?? const [];
      final paid = pays.fold<int>(0, (t, p) => t + _ovInt(p['amount']));
      final debt = _ovInt(c['total_due']) - paid;
      final renews = pays.isEmpty ? null : _ovDate(pays.first['renews_until']);
      if (debt > 0) {
        s
          ..late = true
          ..lateNote = 'باقي عليه MRU ${formatMru(debt)}';
      } else if (renews != null && renews.isBefore(now)) {
        s
          ..late = true
          ..lateNote = 'انتهى تجديده في ${_ovDay(renews)}';
      }
      center.add(s);
    }

    // Money in: accepted requests (by review date) and center payments.
    void income(String key, String Function(Map<String, dynamic>) label) {
      for (final s in rows(key)) {
        // Accepted payments count as income even after the access ended.
        if (s['status'] != 'active' && s['status'] != 'expired') continue;
        final at =
            _ovDate(s['reviewed_at']) ??
            _ovDate(s['starts_at']) ??
            _ovDate(s['created_at']);
        if (at == null) continue;
        incomes.add(_OvMoney(at, _ovInt(s['amount']), label(s)));
      }
    }

    income('subs', (s) => subjects['${s['subject_id']}'] ?? 'اشتراك مادة');
    income('group_subs', (s) => groups['${s['group_id']}'] ?? 'مجموعة');
    income('feature_subs', (s) => 'باقة القسم');
    final centerNames = {for (final s in center) s.id: s.name};
    for (final p in rows('center_payments')) {
      final at = _ovDate(p['paid_at']);
      if (at == null) continue;
      incomes.add(
        _OvMoney(
          at,
          _ovInt(p['amount']),
          'دفع حضوري — ${centerNames['${p['student_id']}'] ?? ''}',
        ),
      );
    }
    for (final e in rows('expenses')) {
      final at = _ovDate(e['spent_at']);
      if (at == null) continue;
      expenses.add(_OvMoney(at, _ovInt(e['amount']), '${e['label'] ?? ''}'));
    }
    this.groups.addAll(groups);
    this.subjects.addAll(subjects);
  }

  final List<Map<String, dynamic>> Function(String) rows;
  final remote = <_OvStudent>[];
  final center = <_OvStudent>[];
  final incomes = <_OvMoney>[];
  final expenses = <_OvMoney>[];
  final groups = <String, String>{};
  final subjects = <String, String>{};

  List<_OvStudent> get all => [...remote, ...center];
  List<_OvStudent> get late => all.where((s) => s.late).toList();

  static bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  int sumOn(List<_OvMoney> list, bool Function(DateTime) when) =>
      list.where((m) => when(m.at)).fold(0, (t, m) => t + m.amount);
}

class AdminOverview extends StatelessWidget {
  const AdminOverview({
    required this.rows,
    required this.wide,
    required this.onAddExpense,
    super.key,
  });

  final List<Map<String, dynamic>> Function(String) rows;
  final bool wide;
  final VoidCallback onAddExpense;

  @override
  Widget build(BuildContext context) {
    final d = _OvData(rows);
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month);
    final total = d.all.length;
    final newThisMonth = d.all
        .where((s) => s.createdAt?.isAfter(monthStart) ?? false)
        .length;
    final todayIn = d.sumOn(d.incomes, (t) => _OvData.sameDay(t, now));
    final todayOut = d.sumOn(d.expenses, (t) => _OvData.sameDay(t, now));
    double share(int n) => total == 0 ? 0 : n / total;

    void openList(String title, List<_OvStudent> list) => pushPage(
      context,
      _OvStudentList(title: title, students: list, data: d),
    );

    final cards = [
      _RingCard(
        icon: Icons.groups_rounded,
        color: _ovPurple,
        value: '$total',
        label: 'جميع الطلاب',
        note: '+$newThisMonth هذا الشهر',
        progress: 1,
        onTap: () => openList('جميع الطلاب', d.all),
      ),
      _RingCard(
        icon: Icons.wifi_rounded,
        color: _ovTeal,
        value: '${d.remote.length}',
        label: 'طلاب عن بعد',
        note: 'عبر التطبيق',
        progress: share(d.remote.length),
        onTap: () => openList('طلاب عن بعد', d.remote),
      ),
      _RingCard(
        icon: Icons.location_on_rounded,
        color: _ovOrange,
        value: '${d.center.length}',
        label: 'طلاب عن قرب',
        note: 'مسجّلون في المركز',
        progress: share(d.center.length),
        onTap: () => openList('طلاب عن قرب', d.center),
      ),
      _RingCard(
        icon: Icons.schedule_rounded,
        color: _ovRed,
        value: '${d.late.length}',
        label: 'متأخرون في الدفع',
        note: d.late.isEmpty ? 'لا أحد' : 'اضغط للتفاصيل',
        progress: share(d.late.length),
        onTap: () => openList('متأخرون في الدفع', d.late),
      ),
      _RingCard(
        icon: Icons.account_balance_wallet_rounded,
        color: _ovGreen,
        value: formatMru(todayIn),
        label: 'دخل اليوم (MRU)',
        note: 'مصاريف اليوم ${formatMru(todayOut)}',
        progress: todayIn + todayOut == 0 ? 0 : todayIn / (todayIn + todayOut),
        onTap: () => pushPage(context, _OvDayMoney(data: d, day: now)),
      ),
    ];

    final lateRemote = d.remote.where((s) => s.late).length;
    final lateCenter = d.center.where((s) => s.late).length;
    final donut = _OvDonutCard(
      total: total,
      parts: [
        (
          'عن بعد — منتظمون',
          d.remote.length - lateRemote,
          _ovTeal,
          () => openList(
            'عن بعد — منتظمون',
            d.remote.where((s) => !s.late).toList(),
          ),
        ),
        (
          'عن قرب — منتظمون',
          d.center.length - lateCenter,
          _ovOrange,
          () => openList(
            'عن قرب — منتظمون',
            d.center.where((s) => !s.late).toList(),
          ),
        ),
        (
          'متأخرون في الدفع',
          lateRemote + lateCenter,
          _ovRed,
          () => openList('متأخرون في الدفع', d.late),
        ),
      ],
    );
    final finance = _OvFinanceCard(data: d, onAddExpense: onAddExpense);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wide)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final c in cards) ...[
                  Expanded(child: c),
                  if (c != cards.last) const SizedBox(width: 14),
                ],
              ],
            ),
          )
        else
          LayoutBuilder(
            builder: (context, box) {
              final w = (box.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [for (final c in cards) SizedBox(width: w, child: c)],
              );
            },
          ),
        const SizedBox(height: 16),
        if (wide)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 2, child: finance),
                const SizedBox(width: 14),
                Expanded(child: donut),
              ],
            ),
          )
        else ...[
          donut,
          const SizedBox(height: 12),
          finance,
        ],
      ],
    );
  }
}

class _OvCard extends StatelessWidget {
  const _OvCard({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(22),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFE8EDF7)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0F1B2A4E),
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: child,
      ),
    ),
  );
}

class _RingCard extends StatelessWidget {
  const _RingCard({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
    required this.note,
    required this.progress,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;
  final String note;
  final double progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _OvCard(
    onTap: onTap,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 92,
          height: 92,
          child: CustomPaint(
            painter: _RingPainter(color: color, progress: progress),
            child: Center(
              child: Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.10),
                ),
                child: Icon(icon, color: color, size: 30),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        FittedBox(
          child: Text(
            value,
            style: const TextStyle(
              fontFamily: Eps.fontNum,
              fontSize: 26,
              fontWeight: FontWeight.w900,
              color: Eps.ink,
            ),
          ),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Eps.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          note,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10, color: color),
        ),
      ],
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.color, required this.progress});

  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 7.0;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    canvas.drawArc(
      rect,
      0,
      2 * pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = color.withValues(alpha: 0.12),
    );
    final sweep = 2 * pi * progress.clamp(0.0, 1.0);
    if (sweep <= 0) return;
    canvas.drawArc(
      rect,
      -pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: -pi / 2,
          endAngle: 3 * pi / 2,
          colors: [color.withValues(alpha: 0.55), color],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.color != color || old.progress != progress;
}

class _OvDonutCard extends StatelessWidget {
  const _OvDonutCard({required this.total, required this.parts});

  final int total;
  final List<(String, int, Color, VoidCallback)> parts;

  @override
  Widget build(BuildContext context) => _OvCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Icon(Icons.donut_large_rounded, color: Eps.blue),
            SizedBox(width: 8),
            Text(
              'توزيع الطلاب',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: Eps.ink,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Center(
          child: SizedBox(
            width: 170,
            height: 170,
            child: CustomPaint(
              painter: _DonutPainter([
                for (final p in parts) (p.$2.toDouble(), p.$3),
              ]),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$total',
                      style: const TextStyle(
                        fontFamily: Eps.fontNum,
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        color: Eps.ink,
                      ),
                    ),
                    const Text(
                      'طالب',
                      style: TextStyle(fontSize: 12, color: Eps.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        for (final p in parts)
          InkWell(
            onTap: p.$4,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: p.$3,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      p.$1,
                      style: const TextStyle(fontSize: 12, color: Eps.ink),
                    ),
                  ),
                  Text(
                    '${p.$2}',
                    style: const TextStyle(
                      fontFamily: Eps.fontNum,
                      fontWeight: FontWeight.w800,
                      color: Eps.ink,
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
  );
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.parts);

  final List<(double, Color)> parts;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 26.0;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final sum = parts.fold<double>(0, (t, p) => t + p.$1);
    if (sum <= 0) {
      canvas.drawArc(
        rect,
        0,
        2 * pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = const Color(0xFFE8EDF7),
      );
      return;
    }
    var start = -pi / 2;
    const gap = 0.03;
    for (final p in parts) {
      if (p.$1 <= 0) continue;
      final sweep = 2 * pi * p.$1 / sum;
      canvas.drawArc(
        rect,
        start,
        sweep > gap * 2 ? sweep - gap : sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = p.$2,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => true;
}

/// Money in and out per day (or per month), with the period's totals.
class _OvFinanceCard extends StatefulWidget {
  const _OvFinanceCard({required this.data, required this.onAddExpense});

  final _OvData data;
  final VoidCallback onAddExpense;

  @override
  State<_OvFinanceCard> createState() => _OvFinanceCardState();
}

class _OvFinanceCardState extends State<_OvFinanceCard> {
  int range = 7;

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final byMonth = range == 12;
    final buckets = <(String, DateTime, DateTime)>[
      for (var i = range - 1; i >= 0; i--)
        if (byMonth)
          (
            '${DateTime(now.year, now.month - i).month}/${DateTime(now.year, now.month - i).year % 100}',
            DateTime(now.year, now.month - i),
            DateTime(now.year, now.month - i + 1),
          )
        else
          (
            _ovDay(today.subtract(Duration(days: i))),
            today.subtract(Duration(days: i)),
            today.subtract(Duration(days: i - 1)),
          ),
    ];
    bool inside(DateTime t, DateTime a, DateTime b) =>
        !t.isBefore(a) && t.isBefore(b);
    final ins = [
      for (final b in buckets) d.sumOn(d.incomes, (t) => inside(t, b.$2, b.$3)),
    ];
    final outs = [
      for (final b in buckets)
        d.sumOn(d.expenses, (t) => inside(t, b.$2, b.$3)),
    ];
    final totalIn = ins.fold(0, (a, b) => a + b);
    final totalOut = outs.fold(0, (a, b) => a + b);
    final top = [...ins, ...outs, 1].reduce(max);

    Widget tab(int value, String label) => Padding(
      padding: const EdgeInsetsDirectional.only(start: 6),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 11)),
        selected: range == value,
        onSelected: (_) => setState(() => range = value),
        selectedColor: Eps.blue,
        labelStyle: TextStyle(color: range == value ? Colors.white : Eps.ink),
        showCheckmark: false,
      ),
    );

    Widget total(String label, int value, Color color) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(label, style: const TextStyle(fontSize: 10, color: Eps.muted)),
            const SizedBox(height: 2),
            FittedBox(
              child: Text(
                'MRU ${formatMru(value)}',
                style: TextStyle(
                  fontFamily: Eps.fontNum,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return _OvCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 8,
            children: [
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.bar_chart_rounded, color: Eps.blue),
                  SizedBox(width: 8),
                  Text(
                    'المداخيل والمصاريف',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Eps.ink,
                    ),
                  ),
                ],
              ),
              Wrap(
                children: [
                  tab(7, '7 أيام'),
                  tab(30, '30 يوماً'),
                  tab(12, '12 شهراً'),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              total('المداخيل', totalIn, _ovGreen),
              const SizedBox(width: 8),
              total('المصاريف', totalOut, _ovRed),
              const SizedBox(width: 8),
              total('الصافي', totalIn - totalOut, Eps.blue),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 190,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < buckets.length; i++)
                  Expanded(
                    child: InkWell(
                      onTap: byMonth
                          ? null
                          : () => pushPage(
                              context,
                              _OvDayMoney(data: d, day: buckets[i].$2),
                            ),
                      child: Tooltip(
                        message:
                            '${buckets[i].$1}\nمداخيل ${formatMru(ins[i])}\nمصاريف ${formatMru(outs[i])}',
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _bar(ins[i] / top, _ovGreen, buckets.length),
                                const SizedBox(width: 2),
                                _bar(outs[i] / top, _ovRed, buckets.length),
                              ],
                            ),
                            const SizedBox(height: 6),
                            if (buckets.length <= 12 || i % 5 == 0)
                              FittedBox(
                                child: Text(
                                  buckets[i].$1,
                                  style: const TextStyle(
                                    fontSize: 9,
                                    color: Eps.muted,
                                  ),
                                ),
                              )
                            else
                              const SizedBox(height: 12),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 8,
            children: [
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _OvLegend(_ovGreen, 'مداخيل'),
                  SizedBox(width: 12),
                  _OvLegend(_ovRed, 'مصاريف'),
                ],
              ),
              FilledButton.icon(
                onPressed: widget.onAddExpense,
                style: FilledButton.styleFrom(backgroundColor: _ovRed),
                icon: const Icon(Icons.remove_circle_outline_rounded, size: 18),
                label: const Text('إضافة مصروف'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bar(double share, Color color, int count) => Container(
    width: count > 12 ? 4 : 12,
    height: 4 + 150 * share,
    decoration: BoxDecoration(
      color: color,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
    ),
  );
}

class _OvLegend extends StatelessWidget {
  const _OvLegend(this.color, this.label);

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(fontSize: 11, color: Eps.ink)),
    ],
  );
}

/// One day's money in and out, item by item.
class _OvDayMoney extends StatelessWidget {
  const _OvDayMoney({required this.data, required this.day});

  final _OvData data;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final ins = data.incomes.where((m) => _OvData.sameDay(m.at, day)).toList();
    final outs = data.expenses
        .where((m) => _OvData.sameDay(m.at, day))
        .toList();
    Widget item(_OvMoney m, Color color, String sign) => ListTile(
      dense: true,
      title: Text(m.label.isEmpty ? '—' : m.label),
      subtitle: Text(
        '${m.at.hour.toString().padLeft(2, '0')}:${m.at.minute.toString().padLeft(2, '0')}',
      ),
      trailing: Text(
        '$sign MRU ${formatMru(m.amount)}',
        style: TextStyle(color: color, fontWeight: FontWeight.w800),
      ),
    );
    return Scaffold(
      appBar: EpsilonAppBar(
        title: 'الحركة المالية ${_ovDay(day)}',
        showLogout: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'المداخيل: MRU ${formatMru(ins.fold(0, (t, m) => t + m.amount))}',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: _ovGreen,
            ),
          ),
          if (ins.isEmpty)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('لا مداخيل', style: TextStyle(color: Eps.muted)),
            ),
          for (final m in ins) item(m, _ovGreen, '+'),
          const Divider(height: 28),
          Text(
            'المصاريف: MRU ${formatMru(outs.fold(0, (t, m) => t + m.amount))}',
            style: const TextStyle(fontWeight: FontWeight.w800, color: _ovRed),
          ),
          if (outs.isEmpty)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('لا مصاريف', style: TextStyle(color: Eps.muted)),
            ),
          for (final m in outs) item(m, _ovRed, '−'),
        ],
      ),
    );
  }
}

/// A list of students; tapping one shows their groups or their center file.
class _OvStudentList extends StatefulWidget {
  const _OvStudentList({
    required this.title,
    required this.students,
    required this.data,
  });

  final String title;
  final List<_OvStudent> students;
  final _OvData data;

  @override
  State<_OvStudentList> createState() => _OvStudentListState();
}

class _OvStudentListState extends State<_OvStudentList> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final q = query.trim().toLowerCase();
    final list = widget.students
        .where(
          (s) =>
              q.isEmpty ||
              s.name.toLowerCase().contains(q) ||
              s.phone.contains(q),
        )
        .toList();
    return Scaffold(
      appBar: EpsilonAppBar(
        title: '${widget.title} (${widget.students.length})',
        showLogout: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'ابحث بالاسم أو الرقم',
            ),
            onChanged: (v) => setState(() => query = v),
          ),
          const SizedBox(height: 12),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text('لا يوجد طلاب', style: TextStyle(color: Eps.muted)),
              ),
            ),
          for (final s in list)
            Card(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: Color(0xFFE8EDF7)),
              ),
              child: ListTile(
                onTap: () => _showStudent(context, s),
                leading: CircleAvatar(
                  backgroundColor: (s.remote ? _ovTeal : _ovOrange).withValues(
                    alpha: 0.15,
                  ),
                  child: Icon(
                    s.remote ? Icons.wifi_rounded : Icons.location_on_rounded,
                    color: s.remote ? _ovTeal : _ovOrange,
                    size: 20,
                  ),
                ),
                title: Text(
                  s.name.isEmpty ? 'طالب' : s.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  [
                    s.remote ? 'عن بعد' : 'عن قرب',
                    if (s.phone.isNotEmpty) s.phone,
                  ].join(' • '),
                ),
                trailing: s.late
                    ? Text(
                        s.lateNote,
                        style: const TextStyle(fontSize: 11, color: _ovRed),
                      )
                    : const Icon(Icons.chevron_left_rounded),
              ),
            ),
        ],
      ),
    );
  }

  void _showStudent(BuildContext context, _OvStudent s) {
    final d = widget.data;
    final now = DateTime.now();
    String state(Map<String, dynamic> r) {
      final status = '${r['status']}';
      final exp = _ovDate(r['expires_at']);
      if (status == 'pending') return 'قيد المراجعة';
      if (status == 'rejected') return 'مرفوض';
      if (exp != null && exp.isBefore(now)) return 'منتهٍ ${_ovDay(exp)}';
      return exp == null ? 'نشط' : 'نشط حتى ${_ovDay(exp)}';
    }

    Widget line(String label, String value, {Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: Eps.muted)),
          ),
          Text(
            value,
            style: TextStyle(fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Text(
        text,
        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
      ),
    );

    final children = <Widget>[];
    if (s.remote) {
      final groups = d
          .rows('group_subs')
          .where((g) => '${g['student_id']}' == s.id)
          .toList();
      final subjects = d
          .rows('subs')
          .where((x) => '${x['student_id']}' == s.id)
          .toList();
      children
        ..add(heading('المجموعات'))
        ..addAll(
          groups.isEmpty
              ? [
                  const Text(
                    'ليس في أي مجموعة',
                    style: TextStyle(color: Eps.muted),
                  ),
                ]
              : [
                  for (final g in groups)
                    line(
                      d.groups['${g['group_id']}'] ?? 'مجموعة',
                      state(g),
                      color: '${g['status']}' == 'active' ? _ovGreen : null,
                    ),
                ],
        )
        ..add(heading('المواد'))
        ..addAll(
          subjects.isEmpty
              ? [const Text('لا اشتراكات', style: TextStyle(color: Eps.muted))]
              : [
                  for (final x in subjects)
                    line(d.subjects['${x['subject_id']}'] ?? 'مادة', state(x)),
                ],
        );
    } else {
      final row = d
          .rows('center_students')
          .where((c) => '${c['id']}' == s.id)
          .firstOrNull;
      final pays = d
          .rows('center_payments')
          .where((p) => '${p['student_id']}' == s.id)
          .toList();
      final paid = pays.fold<int>(0, (t, p) => t + _ovInt(p['amount']));
      final due = _ovInt(row?['total_due']);
      final course = d
          .rows('courses')
          .where((c) => '${c['id']}' == '${row?['course_id']}')
          .firstOrNull;
      final renews = pays.isEmpty ? null : _ovDate(pays.first['renews_until']);
      children
        ..add(heading('المجموعة في المركز'))
        ..add(line('القسم', '${course?['title'] ?? '—'}'))
        ..add(heading('الدفع'))
        ..add(line('المطلوب', 'MRU ${formatMru(due)}'))
        ..add(line('المدفوع', 'MRU ${formatMru(paid)}', color: _ovGreen))
        ..add(
          line(
            'الباقي',
            'MRU ${formatMru(max(0, due - paid))}',
            color: due > paid ? _ovRed : null,
          ),
        )
        ..add(line('التجديد حتى', renews == null ? '—' : _ovDay(renews)))
        ..add(heading('الدفعات'))
        ..addAll(
          pays.isEmpty
              ? [const Text('لا دفعات', style: TextStyle(color: Eps.muted))]
              : [
                  for (final p in pays)
                    line(
                      _ovDate(p['paid_at']) == null
                          ? '—'
                          : _ovDay(_ovDate(p['paid_at'])!),
                      'MRU ${formatMru(_ovInt(p['amount']))}',
                    ),
                ],
        );
      if ('${row?['notes'] ?? ''}'.isNotEmpty) {
        children
          ..add(heading('ملاحظات'))
          ..add(Text('${row!['notes']}'));
      }
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(c).size.height * 0.8,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: (s.remote ? _ovTeal : _ovOrange)
                        .withValues(alpha: 0.15),
                    child: Text(
                      firstLetter(s.name),
                      style: TextStyle(
                        color: s.remote ? _ovTeal : _ovOrange,
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.name.isEmpty ? 'طالب' : s.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          [
                            s.remote ? 'عن بعد' : 'عن قرب',
                            if (s.phone.isNotEmpty) s.phone,
                          ].join(' • '),
                          style: const TextStyle(color: Eps.muted),
                        ),
                      ],
                    ),
                  ),
                  if (s.late)
                    const EpsBadge('متأخر في الدفع', tone: EpsTone.red),
                ],
              ),
              if (s.late)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    s.lateNote,
                    style: const TextStyle(color: _ovRed),
                  ),
                ),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}
