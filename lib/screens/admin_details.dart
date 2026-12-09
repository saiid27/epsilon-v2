part of '../main.dart';

/// One line of an admin detail list.
class AdminDetailLine {
  const AdminDetailLine({
    required this.title,
    required this.subtitle,
    this.trailing = '',
  });

  final String title;
  final String subtitle;
  final String trailing;
}

/// A group of lines (a section, a subject, or all of them), collapsible.
class AdminDetailGroup {
  const AdminDetailGroup({
    required this.title,
    required this.lines,
    this.note = '',
  });

  final String title;
  final String note;
  final List<AdminDetailLine> lines;
}

/// The page behind one overview card: a summary, then the groups.
class AdminDetailPage extends StatelessWidget {
  const AdminDetailPage({
    required this.title,
    required this.summary,
    required this.groups,
    super.key,
  });

  final String title;
  final String summary;
  final List<AdminDetailGroup> groups;

  @override
  Widget build(BuildContext context) {
    return EpsPage(
      title: title,
      children: [
        FlatCard(
          child: Text(
            summary,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Eps.ink,
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (groups.isEmpty)
          const EmptyState(text: 'لا توجد بيانات بعد.')
        else
          for (final g in groups) ...[
            FlatCard(
              child: ExpansionTile(
                initiallyExpanded: groups.length == 1,
                tilePadding: EdgeInsets.zero,
                title: Text(
                  g.title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Eps.ink,
                  ),
                ),
                subtitle: g.note.isEmpty
                    ? null
                    : Text(
                        g.note,
                        style: const TextStyle(
                          fontSize: 9,
                          color: Eps.blue,
                        ),
                      ),
                children: [
                  if (g.lines.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text(
                        'لا يوجد طلاب في هذا القسم.',
                        style: TextStyle(fontSize: 10, color: Eps.muted),
                      ),
                    ),
                  for (final l in g.lines)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        l.title,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Eps.ink,
                        ),
                      ),
                      subtitle: Text(
                        l.subtitle,
                        style: const TextStyle(fontSize: 9, color: Eps.muted),
                      ),
                      trailing: l.trailing.isEmpty
                          ? null
                          : Text(
                              l.trailing,
                              style: const TextStyle(
                                fontSize: 9,
                                color: Eps.ink,
                              ),
                            ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }
}

/// The detail pages behind the overview cards, built from the loaded rows.
class AdminDetails {
  const AdminDetails._();

  static String _text(Object? v) => '${v ?? ''}'.trim();

  static String _day(Object? v) {
    final s = _text(v);
    return s.length >= 10 ? s.substring(0, 10) : s;
  }

  static int _amount(Map<String, dynamic> s) =>
      (s['amount'] as num?)?.toInt() ?? 0;

  static bool _notExpired(Map<String, dynamic> s, DateTime now) {
    final exp = DateTime.tryParse('${s['expires_at']}');
    return exp == null || exp.isAfter(now);
  }

  static Map<String, Map<String, dynamic>> _byId(
    List<Map<String, dynamic>> rows,
  ) => {for (final r in rows) '${r['id']}': r};

  static String _nameOf(Map<String, Map<String, dynamic>> byId, Object? id) {
    final name = _text(byId['$id']?['name']);
    return name.isEmpty ? 'طالب' : name;
  }

  static String _subjectOf(Map<String, Map<String, dynamic>> byId, Object? id) {
    final name = _text(byId['$id']?['name']);
    return name.isEmpty ? 'مادة' : name;
  }

  static Widget students(List<Map<String, dynamic>> students) {
    return AdminDetailPage(
      title: 'الطلاب',
      summary: 'عدد الطلاب: ${students.length}',
      groups: [
        AdminDetailGroup(
          title: 'كل الطلاب',
          lines: [
            for (final s in students)
              AdminDetailLine(
                title: _text(s['name']).isEmpty ? 'طالب' : _text(s['name']),
                subtitle:
                    '${_text(s['phone'])} · ${StudentLine.statusLabel(_text(s['status']))}',
                trailing: _day(s['created_at']),
              ),
          ],
        ),
      ],
    );
  }

  static Widget activeStudents(
    List<Map<String, dynamic>> subs,
    List<Map<String, dynamic>> students,
    List<Map<String, dynamic>> subjects,
    DateTime now,
  ) {
    final studentById = _byId(students);
    final subjectById = _byId(subjects);
    final bySubject = <String, List<String>>{};
    for (final s in subs) {
      if (s['status'] != 'active' || !_notExpired(s, now)) continue;
      bySubject
          .putIfAbsent('${s['student_id']}', () => [])
          .add(_subjectOf(subjectById, s['subject_id']));
    }
    return AdminDetailPage(
      title: 'الطلاب النشطون',
      summary: 'طلاب لديهم اشتراك ساري: ${bySubject.length}',
      groups: [
        AdminDetailGroup(
          title: 'الطلاب',
          lines: [
            for (final e in bySubject.entries)
              AdminDetailLine(
                title: _nameOf(studentById, e.key),
                subtitle: e.value.join('، '),
                trailing: '${e.value.length} مادة',
              ),
          ],
        ),
      ],
    );
  }

  static Widget activeSubscriptions(
    List<Map<String, dynamic>> subs,
    List<Map<String, dynamic>> students,
    List<Map<String, dynamic>> subjects,
  ) {
    final studentById = _byId(students);
    final subjectById = _byId(subjects);
    final active = subs.where((s) => s['status'] == 'active').toList();
    return AdminDetailPage(
      title: 'الاشتراكات النشطة',
      summary: 'عدد الاشتراكات النشطة: ${active.length}',
      groups: [
        AdminDetailGroup(
          title: 'الاشتراكات',
          lines: [
            for (final s in active)
              AdminDetailLine(
                title:
                    '${_nameOf(studentById, s['student_id'])} — ${_subjectOf(subjectById, s['subject_id'])}',
                subtitle: _text(s['expires_at']).isEmpty
                    ? 'بدون تاريخ انتهاء'
                    : 'ينتهي: ${_day(s['expires_at'])}',
                trailing: 'MRU ${formatMru(_amount(s))}',
              ),
          ],
        ),
      ],
    );
  }

  static Widget pendingReceipts(
    List<Map<String, dynamic>> subs,
    List<Map<String, dynamic>> students,
    List<Map<String, dynamic>> subjects,
  ) {
    final studentById = _byId(students);
    final subjectById = _byId(subjects);
    final pending = subs.where((s) => s['status'] == 'pending').toList();
    return AdminDetailPage(
      title: 'وصولات بانتظار المراجعة',
      summary: 'عدد الوصولات بانتظار المراجعة: ${pending.length}',
      groups: [
        AdminDetailGroup(
          title: 'الطلبات',
          lines: [
            for (final s in pending)
              AdminDetailLine(
                title:
                    '${_nameOf(studentById, s['student_id'])} — ${_subjectOf(subjectById, s['subject_id'])}',
                subtitle: 'أُرسل: ${_day(s['created_at'])}',
                trailing: 'MRU ${formatMru(_amount(s))}',
              ),
          ],
        ),
      ],
    );
  }

  static Widget monthRevenue(
    List<Map<String, dynamic>> subs,
    List<Map<String, dynamic>> students,
    List<Map<String, dynamic>> subjects,
    DateTime monthStart,
  ) {
    final studentById = _byId(students);
    final subjectById = _byId(subjects);
    final reviewed = subs.where((s) {
      if (s['status'] != 'active') return false;
      final when = DateTime.tryParse('${s['reviewed_at']}') ?? DateTime(2000);
      return when.isAfter(monthStart);
    }).toList();
    final total = reviewed.fold<int>(0, (sum, s) => sum + _amount(s));
    final bySubject = <String, List<Map<String, dynamic>>>{};
    for (final s in reviewed) {
      bySubject.putIfAbsent('${s['subject_id']}', () => []).add(s);
    }
    return AdminDetailPage(
      title: 'إيراد الشهر',
      summary: 'إيراد الشهر: MRU ${formatMru(total)}',
      groups: [
        for (final e in bySubject.entries)
          AdminDetailGroup(
            title: _subjectOf(subjectById, e.key),
            note:
                'MRU ${formatMru(e.value.fold<int>(0, (sum, s) => sum + _amount(s)))} · ${e.value.length} اشتراك',
            lines: [
              for (final s in e.value)
                AdminDetailLine(
                  title: _nameOf(studentById, s['student_id']),
                  subtitle: 'تمت المراجعة: ${_day(s['reviewed_at'])}',
                  trailing: 'MRU ${formatMru(_amount(s))}',
                ),
            ],
          ),
      ],
    );
  }

  /// Students per section: a student appears under each section where they
  /// have an active subject subscription.
  static Widget sections(
    List<Map<String, dynamic>> courses,
    List<Map<String, dynamic>> subs,
    List<Map<String, dynamic>> students,
    List<Map<String, dynamic>> subjects,
    DateTime now,
  ) {
    final studentById = _byId(students);
    final subjectById = _byId(subjects);
    // section id ('' = no section) -> student id -> subject names.
    final bySection = <String, Map<String, List<String>>>{};
    for (final s in subs) {
      if (s['status'] != 'active' || !_notExpired(s, now)) continue;
      final subject = subjectById['${s['subject_id']}'];
      final section = _text(subject?['course_id']);
      bySection.putIfAbsent(section, () => {}).putIfAbsent(
        '${s['student_id']}',
        () => [],
      ).add(_subjectOf(subjectById, s['subject_id']));
    }
    AdminDetailGroup group(String id, String title) {
      final entries = bySection[id] ?? const <String, List<String>>{};
      return AdminDetailGroup(
        title: title,
        note: '${entries.length} طالب',
        lines: [
          for (final e in entries.entries)
            AdminDetailLine(
              title: _nameOf(studentById, e.key),
              subtitle: e.value.join('، '),
              trailing: _text(studentById['${e.key}']?['phone']),
            ),
        ],
      );
    }

    final groups = [
      for (final c in courses) group('${c['id']}', _text(c['title'])),
      if (bySection.containsKey(''))
        group('', 'بدون قسم'),
    ];
    return AdminDetailPage(
      title: 'الطلاب حسب القسم',
      summary:
          'عدد الأقسام: ${courses.length}. الطالب يظهر في كل قسم فيه إحدى مواد اشتراكه.',
      groups: groups,
    );
  }
}
