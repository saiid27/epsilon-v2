part of '../main.dart';

/// The students who registered, with their payment details; each one can be
/// downloaded as a PDF file. Receipts are loaded once for the whole list, not
/// once per student.
class AdminRegistrationsPage extends StatefulWidget {
  const AdminRegistrationsPage({super.key});

  @override
  State<AdminRegistrationsPage> createState() => _AdminRegistrationsPageState();
}

class _AdminRegistrationsPageState extends State<AdminRegistrationsPage> {
  /// Receipts by student id: the subject, group and package requests.
  Map<String, List<String>> receipts = const {};
  bool loading = true;
  // The search text: a name or a phone number.
  String query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadReceipts());
  }

  Future<void> _loadReceipts() async {
    final learn = LearnScope.read(context);
    final byStudent = <String, List<String>>{};
    void add(String studentId, String? url) {
      final t = (url ?? '').trim();
      if (studentId.isEmpty || t.isEmpty) return;
      final list = byStudent.putIfAbsent(studentId, () => <String>[]);
      if (!list.contains(t)) list.add(t);
    }

    try {
      final results = await Future.wait<List<dynamic>>([
        learn.repo.subscriptions(),
        learn.repo.groupSubscriptions(),
        learn.repo.sectionFeatureSubscriptions(),
      ]);
      for (final s in results[0].cast<EpsSubscription>()) {
        add(s.studentId, s.receiptUrl);
      }
      for (final g in results[1].cast<EpsGroupSub>()) {
        add(g.studentId, g.receiptUrl);
      }
      for (final f in results[2].cast<EpsSectionFeatureSub>()) {
        add(f.studentId, f.receiptUrl);
      }
    } on Object catch (_) {
      // Show the students even if the receipts could not be loaded.
    }
    if (mounted) {
      setState(() {
        receipts = byStudent;
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    // The first registered student comes first; without a time, by name.
    final students = [...store.visibleStudents]
      ..sort((a, b) {
        final ca = a.createdAt;
        final cb = b.createdAt;
        if (ca == null && cb == null) return a.name.compareTo(b.name);
        if (ca == null) return 1;
        if (cb == null) return -1;
        return ca.compareTo(cb);
      });
    final q = query.trim().toLowerCase();
    final shown = q.isEmpty
        ? students
        : students
              .where(
                (s) =>
                    s.name.toLowerCase().contains(q) ||
                    s.phone.toLowerCase().contains(q),
              )
              .toList();
    return EpsPage(
      title: 'تسجيل الطلاب',
      children: [
        const Text(
          'الطلاب المسجّلون مع بيانات دفعهم. اضغط على الطالب لرؤية وصول الدفع.',
          style: TextStyle(fontSize: 10, color: Eps.muted),
        ),
        const SizedBox(height: 12),
        TextField(
          onChanged: (v) => setState(() => query = v),
          decoration: InputDecoration(
            hintText: 'ابحث بالاسم أو رقم الهاتف',
            prefixIcon: const Icon(Icons.search_rounded),
            isDense: true,
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFDDE4F0)),
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (students.isEmpty)
          const EmptyState(text: 'لا يوجد طلاب مسجّلون بعد.')
        else if (shown.isEmpty)
          const EmptyState(text: 'لا يوجد طالب بهذا البحث.')
        else
          for (final s in shown)
            _RegistrationCard(
              student: s,
              courseTitle: store.courseById(s.courseId)?.title ?? 'بدون قسم',
              receipts: receipts[s.id] ?? const [],
              loadingReceipts: loading,
            ),
      ],
    );
  }
}

/// One registered student: number, name, course, status, payment details and
/// the receipt image. Tap to open the details; the PDF button stays.
class _RegistrationCard extends StatelessWidget {
  const _RegistrationCard({
    required this.student,
    required this.courseTitle,
    required this.receipts,
    required this.loadingReceipts,
  });

  final AppUser student;
  final String courseTitle;
  final List<String> receipts;
  final bool loadingReceipts;

  @override
  Widget build(BuildContext context) {
    final s = student;
    // The account's own proof first, then the receipts of the requests.
    final shown = <String>[
      if ((s.paymentProofPath ?? '').trim().isNotEmpty) s.paymentProofPath!.trim(),
      for (final r in receipts)
        if (r != (s.paymentProofPath ?? '').trim()) r,
    ];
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
              shown.length > 1
                  ? 'صور وصول الدفع (${shown.length})'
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
            else if (shown.isEmpty)
              const PaymentProofPreview(
                imagePath: null,
                emptyText: 'لم تصل صورة إثبات دفع',
                height: 160,
              )
            else
              for (final url in shown)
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
  // iPad needs the share sheet anchored to a place on screen, or it throws.
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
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
        sharePositionOrigin: origin,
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
