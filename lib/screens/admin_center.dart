part of '../main.dart';

/// Students who register at the center: their payments, renewals and debts.
class AdminCenterStudentsPage extends StatefulWidget {
  const AdminCenterStudentsPage({super.key});

  @override
  State<AdminCenterStudentsPage> createState() =>
      _AdminCenterStudentsPageState();
}

class _AdminCenterStudentsPageState extends State<AdminCenterStudentsPage> {
  List<EpsCenterStudent> students = [];
  bool loading = true;
  String error = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final list = await LearnScope.read(context).repo.centerStudents();
      if (mounted) {
        setState(() {
          students = list;
          loading = false;
          error = '';
        });
      }
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = friendlyApiError(e);
        });
      }
    }
  }

  String dateText(DateTime d) =>
      '${d.day}/${d.month}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Future<void> addStudent() async {
    final store = StoreScope.of(context);
    final learn = LearnScope.read(context);
    final name = TextEditingController();
    final phone = TextEditingController();
    final due = TextEditingController(text: '0');
    final notes = TextEditingController();
    String? courseId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('طالب حضوري جديد'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  inputFormatters: [nameInputFormatter],
                  decoration: const InputDecoration(labelText: 'الاسم'),
                ),
                TextField(
                  controller: phone,
                  decoration: const InputDecoration(
                    labelText: 'الهاتف (اختياري)',
                  ),
                ),
                DropdownButtonFormField<String?>(
                  initialValue: courseId,
                  decoration: const InputDecoration(labelText: 'القسم'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('بدون قسم'),
                    ),
                    for (final c in store.courses)
                      DropdownMenuItem<String?>(
                        value: c.id,
                        child: Text(c.title),
                      ),
                  ],
                  onChanged: (v) => set(() => courseId = v),
                ),
                TextField(
                  controller: due,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'المبلغ المستحق (MRU)',
                  ),
                ),
                TextField(
                  controller: notes,
                  decoration: const InputDecoration(labelText: 'ملاحظات'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('إلغاء'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    try {
      await learn.repo.addCenterStudent(
        name: name.text,
        phone: phone.text,
        courseId: courseId,
        totalDue: int.tryParse(due.text.trim()) ?? 0,
        notes: notes.text,
      );
      await load();
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyApiError(e))));
      }
    }
  }

  Future<void> addPayment(EpsCenterStudent s) async {
    final learn = LearnScope.read(context);
    final amount = TextEditingController();
    final note = TextEditingController();
    DateTime paidAt = DateTime.now();
    DateTime? renewsUntil;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('دفعة ${s.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: amount,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'المبلغ المدفوع (MRU)',
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('وقت الدفع: ${dateText(paidAt)}'),
                  trailing: const Icon(Icons.edit_calendar_rounded),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: c,
                      initialDate: paidAt,
                      firstDate: DateTime(2024),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) set(() => paidAt = d);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    renewsUntil == null
                        ? 'تجديد الاشتراك حتى: غير محدد'
                        : 'تجديد الاشتراك حتى: ${renewsUntil!.day}/${renewsUntil!.month}/${renewsUntil!.year}',
                  ),
                  trailing: const Icon(Icons.autorenew_rounded),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: c,
                      initialDate:
                          renewsUntil ?? paidAt.add(const Duration(days: 30)),
                      firstDate: DateTime(2024),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) set(() => renewsUntil = d);
                  },
                ),
                TextField(
                  controller: note,
                  decoration: const InputDecoration(labelText: 'ملاحظة'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('إلغاء'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await learn.repo.addCenterPayment(
        studentId: s.id,
        amount: int.tryParse(amount.text.trim()) ?? 0,
        paidAt: paidAt,
        renewsUntil: renewsUntil,
        note: note.text,
      );
      await load();
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyApiError(e))));
      }
    }
  }

  Future<void> removeStudent(EpsCenterStudent s) async {
    final learn = LearnScope.read(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('حذف ${s.name}؟'),
        content: const Text('تُحذف دفعاته أيضاً.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حذف', style: TextStyle(color: Eps.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await learn.repo.deleteCenterStudent(s.id);
    await load();
  }

  void openDetails(EpsCenterStudent s) {
    final store = StoreScope.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ListView(
            shrinkWrap: true,
            children: [
              Text(
                s.name,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                'القسم: ${store.courseById(s.courseId)?.title ?? 'بدون قسم'}',
              ),
              Text(
                'المستحق: ${formatMru(s.totalDue)} MRU • المدفوع: ${formatMru(s.paid)} MRU',
              ),
              Text(
                'الدين: ${formatMru(s.debt)} MRU',
                style: TextStyle(
                  color: s.debt > 0 ? Eps.red : Eps.green,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'الدفعات',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
              if (s.payments.isEmpty) const Text('لا توجد دفعات بعد.'),
              for (final p in s.payments)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${formatMru(p.amount)} MRU • ${dateText(p.paidAt)}',
                  ),
                  subtitle: Text(
                    [
                      if (p.renewsUntil != null)
                        'التجديد حتى ${p.renewsUntil!.day}/${p.renewsUntil!.month}/${p.renewsUntil!.year}',
                      if (p.note.isNotEmpty) p.note,
                    ].join(' • '),
                  ),
                ),
              const SizedBox(height: 8),
              EpsPrimaryButton(
                label: '+ دفعة جديدة',
                icon: Icons.payments_rounded,
                onPressed: () {
                  Navigator.pop(c);
                  addPayment(s);
                },
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(c);
                  removeStudent(s);
                },
                child: const Text(
                  'حذف الطالب',
                  style: TextStyle(color: Eps.red),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final totalDebt = students.fold<int>(0, (sum, s) => sum + s.debt);
    final totalPaid = students.fold<int>(0, (sum, s) => sum + s.paid);
    return EpsPage(
      title: 'الطلاب الحضوريون',
      children: [
        Row(
          children: [
            Expanded(
              child: _Stat(
                label: 'المحصّل',
                value: '${formatMru(totalPaid)} MRU',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _Stat(
                label: 'الديون',
                value: '${formatMru(totalDebt)} MRU',
                alert: totalDebt > 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        EpsPrimaryButton(
          label: '+ طالب حضوري جديد',
          icon: Icons.person_add_alt_1_rounded,
          onPressed: addStudent,
        ),
        const SizedBox(height: 6),
        TextButton.icon(
          onPressed: () => pushPage(context, const AdminExpensesPage()),
          icon: const Icon(Icons.receipt_long_rounded, size: 18),
          label: const Text('المصاريف'),
        ),
        const SizedBox(height: 8),
        if (loading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(),
            ),
          )
        else if (error.isNotEmpty)
          Text(error, style: const TextStyle(color: Eps.red, fontSize: 11))
        else if (students.isEmpty)
          const EmptyState(text: 'لا يوجد طلاب حضوريون بعد.')
        else
          for (final s in students)
            GestureDetector(
              onTap: () => openDetails(s),
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(Eps.radius),
                  boxShadow: Eps.cardShadow,
                ),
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
                      'آخر دفعة: ${s.lastPayment == null ? 'لا توجد' : dateText(s.lastPayment!.paidAt)}',
                      style: const TextStyle(fontSize: 10, color: Eps.muted),
                    ),
                    Text(
                      s.lastPayment?.renewsUntil == null
                          ? 'التجديد: غير محدد'
                          : 'التجديد حتى: ${s.lastPayment!.renewsUntil!.day}/${s.lastPayment!.renewsUntil!.month}/${s.lastPayment!.renewsUntil!.year}',
                      style: const TextStyle(fontSize: 10, color: Eps.muted),
                    ),
                    Text(
                      'الدين: ${formatMru(s.debt)} MRU',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: s.debt > 0 ? Eps.red : Eps.green,
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.alert = false});

  final String label;
  final String value;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(Eps.radius),
        boxShadow: Eps.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10, color: Eps.muted)),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: alert ? Eps.red : Eps.ink,
            ),
          ),
        ],
      ),
    );
  }
}
