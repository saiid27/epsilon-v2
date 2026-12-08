part of '../main.dart';

/// The students who registered, with their payment details; each one can be
/// downloaded as a PDF file.
class AdminRegistrationsPage extends StatelessWidget {
  const AdminRegistrationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final students = [...store.visibleStudents]
      ..sort((a, b) => a.name.compareTo(b.name));
    return EpsPage(
      title: 'تسجيل الطلاب',
      children: [
        const Text(
          'الطلاب المسجّلون مع بيانات دفعهم. حمّل ملف PDF لكل طالب لحفظه أو إرساله.',
          style: TextStyle(fontSize: 10, color: Eps.muted),
        ),
        const SizedBox(height: 12),
        if (students.isEmpty)
          const EmptyState(text: 'لا يوجد طلاب مسجّلون بعد.')
        else
          for (final s in students)
            _RegistrationCard(
              student: s,
              courseTitle: store.courseById(s.courseId)?.title ?? 'بدون قسم',
            ),
      ],
    );
  }
}

/// One registered student: number, name, course, status, payment details and
/// the receipt image. Tap to open the details; the PDF button stays.
class _RegistrationCard extends StatefulWidget {
  const _RegistrationCard({required this.student, required this.courseTitle});

  final AppUser student;
  final String courseTitle;

  @override
  State<_RegistrationCard> createState() => _RegistrationCardState();
}

class _RegistrationCardState extends State<_RegistrationCard> {
  /// Every receipt this student sent: the account's own proof and the
  /// receipts of the subject, group and package requests.
  List<String> receipts = const [];
  bool loadingReceipts = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadReceipts());
  }

  Future<void> _loadReceipts() async {
    final learn = LearnScope.read(context);
    final id = widget.student.id;
    final urls = <String>[];
    void add(String? url) {
      final t = (url ?? '').trim();
      if (t.isNotEmpty && !urls.contains(t)) urls.add(t);
    }

    add(widget.student.paymentProofPath);
    try {
      final subs = await learn.repo.subscriptions(studentId: id);
      final groups = await learn.repo.groupSubscriptions(studentId: id);
      final features = await learn.repo.sectionFeatureSubscriptions(
        studentId: id,
      );
      for (final s in subs) {
        add(s.receiptUrl);
      }
      for (final g in groups) {
        add(g.receiptUrl);
      }
      for (final f in features) {
        add(f.receiptUrl);
      }
    } on Object catch (_) {
      // Keep whatever could be loaded; the account's own proof still shows.
    }
    if (mounted) {
      setState(() {
        receipts = urls;
        loadingReceipts = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.student;
    final courseTitle = widget.courseTitle;
    final status = switch (s.status) {
      AccountStatus.active => 'مفعّل',
      AccountStatus.blocked => 'مجمّد',
      AccountStatus.pending => 'بانتظار القبول',
      AccountStatus.rejected => 'مرفوض',
    };
    final expires = s.subscriptionExpiresAt == null
        ? '-'
        : '${s.subscriptionExpiresAt!.day}/${s.subscriptionExpiresAt!.month}/${s.subscriptionExpiresAt!.year}';

    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(fontSize: 11, color: Eps.muted),
            ),
          ),
          Expanded(
            child: Text(
              value.trim().isEmpty ? '-' : value,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(Eps.radius),
        boxShadow: Eps.cardShadow,
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          title: Text(
            s.name,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
          ),
          subtitle: Text(
            '${s.phone} • $courseTitle',
            style: const TextStyle(fontSize: 10, color: Eps.muted),
          ),
          trailing: IconButton(
            tooltip: 'تحميل PDF',
            onPressed: () => downloadRegistrationPdf(context, s),
            icon: const Icon(Icons.picture_as_pdf_rounded),
          ),
          children: [
            row('رقم الطالب', s.phone),
            row('الاسم', s.name),
            row('القسم', courseTitle),
            row('الحالة', status),
            row('ينتهي الاشتراك', expires),
            const Divider(height: 18),
            row('رقم المُرسِل', s.paymentSenderPhone ?? ''),
            row('المبلغ', s.paymentAmount),
            const SizedBox(height: 8),
            Text(
              receipts.length > 1
                  ? 'صور وصول الدفع (${receipts.length})'
                  : 'صورة وصل الدفع',
              style: const TextStyle(fontSize: 11, color: Eps.muted),
            ),
            const SizedBox(height: 6),
            if (loadingReceipts)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else if (receipts.isEmpty)
              const PaymentProofPreview(
                imagePath: null,
                emptyText: 'لم تصل صورة إثبات دفع',
                height: 160,
              )
            else
              for (final url in receipts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: PaymentProofPreview(
                    imagePath: url,
                    emptyText: 'لم تصل صورة إثبات دفع',
                    height: 220,
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// Builds a PDF with the student's details and payment, then shares it.
Future<void> downloadRegistrationPdf(BuildContext context, AppUser s) async {
  final store = StoreScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    final fontBytes = await rootBundle.load('assets/fonts/SFArabic.ttf');
    final arabic = pw.Font.ttf(fontBytes);
    final doc = pw.Document();

    // The payment receipt, when it is an image.
    pw.MemoryImage? receipt;
    final proof = s.paymentProofPath ?? '';
    final bytes = imageBytesFromDataUri(proof);
    if (bytes != null) {
      receipt = pw.MemoryImage(bytes);
    }

    final course = store.courseById(s.courseId)?.title ?? 'بدون قسم';
    final expires = s.subscriptionExpiresAt == null
        ? '-'
        : '${s.subscriptionExpiresAt!.day}/${s.subscriptionExpiresAt!.month}/${s.subscriptionExpiresAt!.year}';
    final status = switch (s.status) {
      AccountStatus.active => 'مفعّل',
      AccountStatus.blocked => 'مجمّد',
      AccountStatus.pending => 'بانتظار',
      AccountStatus.rejected => 'مرفوض',
    };

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        theme: pw.ThemeData.withFont(base: arabic, bold: arabic),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'Epsilon Education - تسجيل طالب',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 16),
            pw.Text(
              'الاسم: ${s.name}',
              style: const pw.TextStyle(fontSize: 13),
            ),
            pw.Text(
              'الهاتف: ${s.phone}',
              style: const pw.TextStyle(fontSize: 13),
            ),
            pw.Text('القسم: $course', style: const pw.TextStyle(fontSize: 13)),
            pw.Text('الحالة: $status', style: const pw.TextStyle(fontSize: 13)),
            pw.Text(
              'ينتهي الاشتراك: $expires',
              style: const pw.TextStyle(fontSize: 13),
            ),
            pw.SizedBox(height: 14),
            pw.Text(
              'بيانات الدفع',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              'المبلغ: ${s.paymentAmount.isEmpty ? '-' : s.paymentAmount}',
              style: const pw.TextStyle(fontSize: 13),
            ),
            pw.Text(
              'رقم المُرسِل: ${s.paymentSenderPhone ?? '-'}',
              style: const pw.TextStyle(fontSize: 13),
            ),
            pw.SizedBox(height: 12),
            if (receipt != null)
              pw.Image(receipt, height: 420, fit: pw.BoxFit.contain)
            else
              pw.Text(
                'لا توجد صورة وصل مرفقة.',
                style: const pw.TextStyle(fontSize: 12),
              ),
          ],
        ),
      ),
    );

    final dir = await getApplicationDocumentsDirectory();
    final file = File(
      '${dir.path}/registration_${safeFileSegment(s.phone)}.pdf',
    );
    await file.writeAsBytes(await doc.save(), flush: true);
    await share.SharePlus.instance.share(
      share.ShareParams(
        files: [share.XFile(file.path, mimeType: 'application/pdf')],
      ),
    );
  } on Object catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(friendlyApiError(e))));
  }
}

/// The date and time of a request, in local time (for example 30/11/2026 14:05).
String formatRequestDateTime(DateTime d) {
  final t = d.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(t.day)}/${two(t.month)}/${t.year} ${two(t.hour)}:${two(t.minute)}';
}
