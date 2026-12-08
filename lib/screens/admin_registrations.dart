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
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(Eps.radius),
                boxShadow: Eps.cardShadow,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.name,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          '${s.phone} • ${store.courseById(s.courseId)?.title ?? 'بدون قسم'}',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Eps.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => downloadRegistrationPdf(context, s),
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                    label: const Text('PDF'),
                  ),
                ],
              ),
            ),
      ],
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
