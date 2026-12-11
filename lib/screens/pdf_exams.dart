part of '../main.dart';

/// A PDF exam in a subject's list. It opens the exam and the answer upload.
class PdfExamRow extends StatelessWidget {
  const PdfExamRow({required this.exam, super.key});

  final EpsQuiz exam;

  @override
  Widget build(BuildContext context) {
    final learn = LearnScope.of(context);
    final allowed = exam.subjectId == null
        ? learn.isSubscribed
        : learn.hasAccess(exam.subjectId);
    return _ListRow(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Eps.orangeSoft,
          borderRadius: BorderRadius.circular(13),
        ),
        child: const Icon(
          Icons.picture_as_pdf_rounded,
          color: Color(0xFFD78500),
          size: 20,
        ),
      ),
      title: exam.title,
      subtitle: 'اختبار PDF • ${exam.xpReward} XP',
      onTap: () {
        if (allowed) {
          pushPage(context, PdfExamScreen(exam: exam));
        } else if (exam.subjectId != null) {
          showLockedSheet(context, exam.subjectId!);
        }
      },
    );
  }
}

/// A PDF exam: the student opens the paper, solves it, and uploads the answer.
/// The admin's grade and note show here once they are set.
class PdfExamScreen extends StatefulWidget {
  const PdfExamScreen({required this.exam, super.key});

  final EpsQuiz exam;

  @override
  State<PdfExamScreen> createState() => _PdfExamScreenState();
}

class _PdfExamScreenState extends State<PdfExamScreen> {
  EpsQuizSubmission? submission;
  bool loading = true;
  bool busy = false;
  String error = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  Future<void> load() async {
    final learn = LearnScope.read(context);
    final id = learn.userId;
    if (id == null) {
      if (mounted) setState(() => loading = false);
      return;
    }
    try {
      final s = await learn.repo.mySubmission(widget.exam.id, id);
      if (mounted) setState(() => submission = s);
    } on Object catch (e) {
      if (mounted) setState(() => error = 'تعذر التحميل: $e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> upload() async {
    final learn = LearnScope.read(context);
    final id = learn.userId;
    if (id == null) return;
    final picked = await NativeFilePicker.pickPdfOrImage();
    if (picked == null) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final bytes =
          NativeFilePicker.webFiles[picked.path] ??
          await File(picked.path).readAsBytes();
      if (bytes.length > 10 * 1024 * 1024) {
        throw StateError('الملف أكبر من 10 ميغابايت.');
      }
      final url = await learn.repo.uploadExamFile(
        bytes,
        'answers/${widget.exam.id}/$id',
      );
      await learn.repo.submitQuizFile(
        quizId: widget.exam.id,
        studentId: id,
        fileUrl: url,
        fileName: picked.name,
      );
      await load();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تم إرسال إجابتك')));
      }
    } on Object catch (e) {
      if (mounted)
        setState(() => error = 'تعذر الإرسال: ${friendlyApiError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = submission;
    final graded = s?.grade != null;
    final hasPaper = widget.exam.pdfUrl.isNotEmpty;
    return EpsPage(
      title: widget.exam.title,
      bottom: graded
          ? null
          : EpsPrimaryButton(
              label: s == null
                  ? 'رفع إجابتي (PDF أو صورة)'
                  : 'إعادة رفع إجابتي',
              icon: Icons.upload_file_rounded,
              loading: busy,
              onPressed: busy || loading ? null : upload,
            ),
      children: [
        FlatCard(
          child: const Text(
            'حمّل الاختبار وحلّه على ورقة، ثم صوّر إجابتك (صورة) أو احفظها PDF وارفعها هنا. ستظهر نتيجتك في هذه الصفحة بعد التصحيح.',
            style: TextStyle(fontSize: 10, color: Eps.muted, height: 1.6),
          ),
        ),
        const SizedBox(height: 10),
        EpsPrimaryButton(
          label: hasPaper ? 'عرض الاختبار' : 'الاختبار لم يُرفع بعد',
          icon: Icons.description_outlined,
          onPressed: hasPaper
              ? () => pushPage(
                  context,
                  SecureContentViewerPage(
                    title: widget.exam.title,
                    url: widget.exam.pdfUrl,
                    kind: SecureContentKind.pdf,
                  ),
                )
              : null,
        ),
        const SizedBox(height: 10),
        FlatCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (loading)
                const LinearProgressIndicator()
              else if (s == null)
                const Text(
                  'لم ترسل إجابتك بعد.',
                  style: TextStyle(fontSize: 11, color: Eps.ink),
                )
              else if (!graded)
                Text(
                  'أُرسلت إجابتك (${s.fileName}). بانتظار تصحيح الإدارة.',
                  style: const TextStyle(fontSize: 11, color: Eps.ink),
                )
              else ...[
                Text(
                  'نتيجتك: ${s.grade!.toStringAsFixed(s.grade! % 1 == 0 ? 0 : 1)} / ${s.maxGrade.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: Eps.ink,
                  ),
                ),
                if (s.feedback.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    s.feedback,
                    style: const TextStyle(fontSize: 10, color: Eps.muted),
                  ),
                ],
              ],
              if (error.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  error,
                  style: const TextStyle(color: Eps.red, fontSize: 10),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
