part of '../main.dart';

/// Admin: one student's profile. Shows whether the account is active, the
/// WhatsApp number, faculty and level, the subscriptions, and the progress in
/// each subject the student subscribed to.
class AdminStudentProfile extends StatefulWidget {
  const AdminStudentProfile({
    required this.student,
    required this.subjects,
    required this.lessons,
    required this.subs,
    super.key,
  });

  final Map<String, dynamic> student;
  final List<Map<String, dynamic>> subjects;
  final List<Map<String, dynamic>> lessons;
  final List<Map<String, dynamic>> subs;

  @override
  State<AdminStudentProfile> createState() => _AdminStudentProfileState();
}

class _AdminStudentProfileState extends State<AdminStudentProfile> {
  /// Lesson ids the student has completed; null while loading.
  Set<String>? completed;
  late String status = '${widget.student['status'] ?? ''}';
  bool saving = false;
  String error = '';

  String get studentId => '${widget.student['id']}';

  @override
  void initState() {
    super.initState();
    loadProgress();
  }

  Future<void> loadProgress() async {
    // No subscribed subjects: nothing to show, so skip the request.
    final hasSubs = widget.subs.any((x) => '${x['student_id']}' == studentId);
    if (!hasSubs) {
      if (mounted) setState(() => completed = {});
      return;
    }
    if (mounted) {
      setState(() {
        completed = null;
        error = '';
      });
    }
    // Safari reports dropped connections as "Load failed"; retry a few times
    // before telling the admin.
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final rows = await Supabase.instance.client
            .from('lesson_progress')
            .select('lesson_id')
            .eq('student_id', studentId)
            .eq('completed', true);
        if (mounted) {
          setState(() {
            completed = {
              for (final r in rows as List) '${(r as Map)['lesson_id']}',
            };
          });
        }
        return;
      } on Object {
        if (attempt < 2) {
          await Future<void>.delayed(
            Duration(milliseconds: 600 * (attempt + 1)),
          );
        }
      }
    }
    if (mounted) {
      setState(() {
        completed = {};
        error = 'تعذر تحميل التقدم، تحقق من الاتصال ثم أعد المحاولة.';
      });
    }
  }

  Future<void> setStatus(String next) async {
    setState(() {
      saving = true;
      error = '';
    });
    try {
      await Supabase.instance.client
          .from('users')
          .update({'status': next})
          .eq('id', studentId);
      if (mounted) setState(() => status = next);
    } on Object catch (e) {
      if (mounted) setState(() => error = 'تعذر تغيير الحالة: $e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> openWhatsapp(String number) async {
    final digits = number.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return;
    await launchUrl(
      Uri.parse('https://wa.me/$digits'),
      mode: LaunchMode.externalApplication,
    );
  }

  String _subjectName(Object? id) {
    for (final s in widget.subjects) {
      if ('${s['id']}' == '$id') return '${s['name'] ?? ''}';
    }
    return 'مادة';
  }

  String _statusLabel(String s) => switch (s) {
    'active' => 'نشط',
    'pending' => 'بانتظار التفعيل',
    'frozen' => 'مجمّد',
    _ => s.isEmpty ? 'غير محدد' : s,
  };

  String _subStatusLabel(String s) => switch (s) {
    'active' => 'نشط',
    'pending' => 'بانتظار المراجعة',
    'rejected' => 'مرفوض',
    'expired' => 'منتهٍ',
    _ => s,
  };

  String _date(Object? v) {
    final d = DateTime.tryParse('${v ?? ''}');
    return d == null ? '-' : _ymd(d);
  }

  /// One subscription: subject, status, start and end, with an edit button.
  Widget _subLine(Map<String, dynamic> x) {
    final full = '${x['access'] ?? 'full'}' != 'groups';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_subjectName(x['subject_id'])}'
                  '${full ? '' : ' (المجموعة فقط)'}: '
                  '${_subStatusLabel('${x['status'] ?? ''}')}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Eps.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'من ${_date(x['starts_at'] ?? x['created_at'])} '
                  'إلى ${_date(x['expires_at'])}',
                  style: const TextStyle(fontSize: 10, color: Eps.muted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'تعديل التواريخ والحالة',
            icon: const Icon(Icons.edit_calendar_rounded, size: 19),
            onPressed: () async {
              final saved = await editSubscriptionDialog(
                context,
                table: 'subject_subscriptions',
                id: '${x['id']}',
                title: _subjectName(x['subject_id']),
                startsAt: DateTime.tryParse(
                  '${x['starts_at'] ?? x['created_at'] ?? ''}',
                ),
                expiresAt: DateTime.tryParse('${x['expires_at'] ?? ''}'),
                status: '${x['status'] ?? ''}',
                defaultMonths: full ? 12 : 1,
              );
              if (saved != null && mounted) setState(() => x.addAll(saved));
            },
          ),
        ],
      ),
    );
  }

  Widget _card(List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: FlatCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    ),
  );

  Widget _line(String label, String value) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text(
      '$label: $value',
      style: const TextStyle(fontSize: 11, color: Eps.ink),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = widget.student;
    final name = '${s['name'] ?? ''}'.trim();
    final whatsapp = '${s['whatsapp'] ?? ''}'.trim();
    final isActive = status == 'active';

    // Subjects the student subscribed to (any status), with their progress.
    final mySubs = widget.subs
        .where((x) => '${x['student_id']}' == studentId)
        .toList();
    final subjectIds = {for (final x in mySubs) '${x['subject_id']}'};
    final done = completed ?? const <String>{};

    return EpsPage(
      title: name.isEmpty ? 'طالب' : name,
      children: [
        _card([
          Text(
            name.isEmpty ? 'طالب' : name,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: Eps.ink,
            ),
          ),
          _line('الهاتف', '${s['phone'] ?? '-'}'),
          _line(
            'الواتساب',
            whatsapp.isEmpty ? 'لم يُدخل رقم واتساب بعد' : whatsapp,
          ),
          if (whatsapp.isNotEmpty) ...[
            const SizedBox(height: 10),
            EpsPrimaryButton(
              label: 'مراسلة على واتساب',
              icon: Icons.chat_rounded,
              onPressed: () => openWhatsapp(whatsapp),
            ),
          ],
          const SizedBox(height: 8),
          _line(
            'الجلسة',
            '${s['active_device_id'] ?? ''}'.trim().isEmpty
                ? 'غير مسجّل دخول الآن'
                : 'مسجّل دخول على هاتف',
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Eps.red,
              side: const BorderSide(color: Color(0xFFF6CDD2)),
              minimumSize: const Size.fromHeight(42),
            ),
            onPressed: () async {
              await endStudentSession(
                context,
                studentId,
                name.isEmpty ? 'الطالب' : name,
              );
              if (mounted) {
                setState(() => s['active_device_id'] = null);
              }
            },
            icon: const Icon(Icons.logout_rounded),
            label: const Text('تسجيل خروج الطالب من جلسته'),
          ),
        ]),
        _card([
          const Text(
            'الحالة',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          EpsBadge(
            _statusLabel(status),
            tone: isActive ? EpsTone.green : EpsTone.gray,
          ),
          const SizedBox(height: 10),
          EpsPrimaryButton(
            label: isActive ? 'تجميد الحساب' : 'تفعيل الحساب',
            icon: isActive ? Icons.pause_circle_outline : Icons.check_rounded,
            loading: saving,
            onPressed: saving
                ? null
                : () => setStatus(isActive ? 'frozen' : 'active'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Eps.red,
              side: const BorderSide(color: Color(0xFFF6CDD2)),
              minimumSize: const Size.fromHeight(44),
            ),
            onPressed: () => endStudentSession(
              context,
              studentId,
              name.isEmpty ? 'الطالب' : name,
            ),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('تسجيل خروج من الجلسة (بدون تجميد)'),
          ),
        ]),
        _card([
          const Text(
            'الكلية والمستوى',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
          _line(
            'الكلية',
            '${(s['university'] ?? '').toString().isEmpty ? '-' : s['university']}',
          ),
          _line(
            'المستوى',
            '${(s['level'] ?? '').toString().isEmpty ? '-' : s['level']}',
          ),
          _line('نقاط XP', '${s['xp'] ?? 0}'),
        ]),
        _card([
          Text(
            'الاشتراكات (${mySubs.length})',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
          if (mySubs.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'لا توجد اشتراكات.',
                style: TextStyle(fontSize: 10, color: Eps.muted),
              ),
            ),
          for (final x in mySubs) _subLine(x),
        ]),
        _card([
          const Text(
            'التقدم في الدروس',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
          ),
          if (completed == null)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(),
            )
          else if (subjectIds.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'لا توجد مواد مشترك فيها.',
                style: TextStyle(fontSize: 10, color: Eps.muted),
              ),
            )
          else
            for (final id in subjectIds)
              Builder(
                builder: (_) {
                  final lessons = widget.lessons
                      .where(
                        (l) =>
                            '${l['subject_id']}' == id &&
                            l['is_published'] != false,
                      )
                      .toList();
                  final finished = lessons
                      .where((l) => done.contains('${l['id']}'))
                      .length;
                  final total = lessons.length;
                  return Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_subjectName(id)} — $finished من $total درس',
                          style: const TextStyle(fontSize: 11, color: Eps.ink),
                        ),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                          value: total == 0 ? 0 : finished / total,
                          color: Eps.blue,
                          backgroundColor: Eps.blueSoft,
                        ),
                      ],
                    ),
                  );
                },
              ),
          if (error.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(error, style: const TextStyle(color: Eps.red, fontSize: 10)),
            if (error.startsWith('تعذر تحميل التقدم'))
              TextButton.icon(
                onPressed: loadProgress,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('إعادة المحاولة'),
              ),
          ],
        ]),
      ],
    );
  }
}
