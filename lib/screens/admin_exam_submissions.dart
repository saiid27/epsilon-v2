part of '../main.dart';

/// Admin: the PDF answers of one exam. Open each answer, grade it, and the
/// student is told the result in the app.
class AdminQuizSubmissions extends StatefulWidget {
  const AdminQuizSubmissions({
    required this.quizId,
    required this.title,
    super.key,
  });

  final String quizId;
  final String title;

  @override
  State<AdminQuizSubmissions> createState() => _AdminQuizSubmissionsState();
}

class _AdminQuizSubmissionsState extends State<AdminQuizSubmissions> {
  List<EpsQuizSubmission>? items;
  String error = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  LearnRepository get repo => LearnScope.read(context).repo;

  Future<void> load() async {
    try {
      final list = await repo.quizSubmissions(widget.quizId);
      if (mounted) setState(() => items = list);
    } on Object catch (e) {
      if (mounted) setState(() => error = 'تعذر التحميل: $e');
    }
  }

  Future<void> grade(EpsQuizSubmission s) async {
    final result = await showDialog<({double grade, String feedback})>(
      context: context,
      builder: (_) =>
          _GradeDialog(initialGrade: s.grade, initialFeedback: s.feedback),
    );
    if (result == null || !mounted) return;
    try {
      await repo.gradeQuizSubmission(
        submission: s,
        quizTitle: widget.title,
        grade: result.grade,
        feedback: result.feedback,
      );
      await load();
    } on Object catch (e) {
      if (mounted)
        setState(() => error = 'تعذر حفظ التصحيح: ${friendlyApiError(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = items;
    return EpsPage(
      title: 'إجابات: ${widget.title}',
      children: [
        if (error.isNotEmpty)
          Text(error, style: const TextStyle(color: Eps.red, fontSize: 10)),
        if (list == null)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (list.isEmpty)
          const EmptyState(text: 'لم يرسل أحد إجابته بعد.')
        else
          for (final s in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: FlatCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.studentName.isEmpty ? 'طالب' : s.studentName,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Eps.ink,
                      ),
                    ),
                    Text(
                      '${s.studentPhone} • أُرسلت: ${s.submittedAt == null ? '' : '${s.submittedAt!.toLocal()}'.substring(0, 10)}',
                      style: const TextStyle(fontSize: 9, color: Eps.muted),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.grade == null
                          ? 'بانتظار التصحيح'
                          : 'العلامة: ${s.grade!.toStringAsFixed(s.grade! % 1 == 0 ? 0 : 1)} / ${s.maxGrade.toStringAsFixed(0)}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: s.grade == null ? Eps.orange : Eps.blue,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        TextButton.icon(
                          onPressed: () => pushPage(
                            context,
                            SecureContentViewerPage(
                              title: s.studentName,
                              url: s.fileUrl,
                              kind: SecureContentKind.pdf,
                            ),
                          ),
                          icon: const Icon(
                            Icons.description_outlined,
                            size: 16,
                          ),
                          label: const Text('فتح الإجابة'),
                        ),
                        const Spacer(),
                        FilledButton(
                          onPressed: () => grade(s),
                          child: Text(
                            s.grade == null ? 'تصحيح' : 'تعديل التصحيح',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _GradeDialog extends StatefulWidget {
  const _GradeDialog({
    required this.initialGrade,
    required this.initialFeedback,
  });

  final double? initialGrade;
  final String initialFeedback;

  @override
  State<_GradeDialog> createState() => _GradeDialogState();
}

class _GradeDialogState extends State<_GradeDialog> {
  late final TextEditingController grade = TextEditingController(
    text: widget.initialGrade == null ? '' : '${widget.initialGrade}',
  );
  late final TextEditingController feedback = TextEditingController(
    text: widget.initialFeedback,
  );
  String? error;

  @override
  void dispose() {
    grade.dispose();
    feedback.dispose();
    super.dispose();
  }

  void save() {
    final v = double.tryParse(grade.text.trim().replaceAll(',', '.'));
    if (v == null || v < 0 || v > 20) {
      setState(() => error = 'أدخل علامة من 0 إلى 20.');
      return;
    }
    Navigator.of(context).pop((grade: v, feedback: feedback.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تصحيح الإجابة'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: grade,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'العلامة من 20'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: feedback,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'ملاحظة للطالب (اختياري)',
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 6),
            Text(error!, style: const TextStyle(color: Eps.red, fontSize: 11)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(onPressed: save, child: const Text('حفظ')),
      ],
    );
  }
}
