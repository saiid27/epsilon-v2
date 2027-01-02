part of '../main.dart';

/// The admin's control of the groups: add a group to a subject, name it, set
/// its price, lock or open it, and show or hide it from the students.
class AdminGroups extends StatefulWidget {
  const AdminGroups({super.key});

  @override
  State<AdminGroups> createState() => _AdminGroupsState();
}

class _AdminGroupsState extends State<AdminGroups> {
  bool busy = false;

  /// The teacher accounts, loaded by this page itself: the app data of an
  /// admin account may not hold them, which left the teacher lists empty.
  List<EpsTeacher> _teachers = [];

  List<EpsTeacher> get teachers =>
      _teachers.isNotEmpty ? _teachers : LearnScope.read(context).teachers;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadTeachers());
  }

  /// The subjects, loaded here for the same reason (names over each group).
  List<EpsSubject> _subjects = [];

  EpsSubject? subjectById(String id) =>
      _subjects.where((s) => s.id == id).firstOrNull ??
      LearnScope.read(context).subjectById(id);

  Future<void> _loadTeachers() async {
    final repo = LearnScope.read(context).repo;
    try {
      final list = await repo.teachers();
      if (mounted) setState(() => _teachers = list);
    } on Object {
      // The lists fall back to the app data.
    }
    try {
      final list = await repo.subjects();
      if (mounted) setState(() => _subjects = list);
    } on Object {
      // Same.
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    final learn = LearnScope.read(context);
    setState(() => busy = true);
    try {
      await action();
      final uid = learn.userId;
      if (uid != null) await learn.load(uid);
      learn.chatGroups = await learn.repo.allChatGroups();
      await _loadTeachers();
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyApiError(e))));
      }
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> addGroup() async {
    final learn = LearnScope.read(context);
    final user = StoreScope.of(context).currentUser;
    // The subjects may not be loaded yet for this screen: fetch them.
    var subjects = _subjects.where((s) => s.isActive).toList();
    if (subjects.isEmpty) subjects = learn.subjects;
    if (subjects.isEmpty) {
      try {
        subjects = (await learn.repo.subjects())
            .where((s) => s.isActive)
            .toList();
      } on Object catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(friendlyApiError(e))));
        }
        return;
      }
    }
    if (subjects.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لا توجد مواد بعد. أضف مادة أولاً')),
        );
      }
      return;
    }
    var subjectId = subjects.first.id;
    final name = TextEditingController();
    final price = TextEditingController(text: '0');
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('مجموعة جديدة'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: subjectId,
                decoration: const InputDecoration(labelText: 'المادة'),
                items: [
                  for (final s in subjects)
                    DropdownMenuItem(value: s.id, child: Text(s.displayName)),
                ],
                onChanged: (v) => set(() => subjectId = v ?? subjectId),
              ),
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'اسم المجموعة'),
              ),
              TextField(
                controller: price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'سعر الاشتراك (MRU / شهر)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('إلغاء'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('إنشاء'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    await _run(
      () => learn.repo.createChatGroup(
        subjectId: subjectId,
        name: name.text,
        price: int.tryParse(price.text.trim()) ?? 0,
        createdBy: user?.id,
      ),
    );
  }

  /// Links the subject (and its groups) to the teacher who teaches it.
  /// Links the subject (and so its groups) to a faculty, or to 'أخرى'.
  Future<void> linkFaculty(EpsSubject subject) async {
    final learn = LearnScope.read(context);
    final faculties = await learn.repo.approvedFaculties();
    if (!mounted) return;
    String? value = subject.faculty.isEmpty ? null : subject.faculty;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('كلية ${subject.displayName}'),
          content: DropdownButtonFormField<String>(
            initialValue: value,
            decoration: const InputDecoration(labelText: 'الكلية'),
            items: [
              for (final f in faculties)
                DropdownMenuItem(value: f.name, child: Text(f.label)),
              const DropdownMenuItem(value: 'أخرى', child: Text('أخرى')),
            ],
            onChanged: (v) => set(() => value = v),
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
    if (ok != true || value == null) return;
    await _run(
      () => learn.repo.updateRowBy(
        table: 'subjects',
        column: 'id',
        key: subject.id,
        values: {'faculty': value},
      ),
    );
  }

  Future<void> linkTeacher(EpsSubject subject) async {
    final learn = LearnScope.read(context);
    String? teacherId = subject.teacherId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('أستاذ ${subject.displayName}'),
          content: DropdownButtonFormField<String?>(
            initialValue: teachers.any((t) => t.id == teacherId)
                ? teacherId
                : null,
            decoration: const InputDecoration(labelText: 'الأستاذ'),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('بدون أستاذ'),
              ),
              for (final t in teachers)
                DropdownMenuItem<String?>(value: t.id, child: Text(t.name)),
            ],
            onChanged: (v) => set(() => teacherId = v),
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
    await _run(
      () => learn.repo.updateRowBy(
        table: 'subjects',
        column: 'id',
        key: subject.id,
        values: {'teacher_id': teacherId},
      ),
    );
  }

  /// The admin ticks any number of teachers for one group, and can come back
  /// to add or remove some at any time.
  Future<void> linkGroupTeachers(EpsChatGroup g) async {
    final learn = LearnScope.read(context);
    final chosen = {...g.teacherIds};
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(
            'أساتذة ${g.name.isNotEmpty ? g.name : 'المجموعة'} (${chosen.length})',
          ),
          content: SizedBox(
            width: 380,
            child: teachers.isEmpty
                ? const Text('لا يوجد أساتذة. أضفهم من صفحة الأساتذة أولاً.')
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final t in teachers)
                        CheckboxListTile(
                          value: chosen.contains(t.id),
                          title: Text(t.name),
                          onChanged: (v) => set(
                            () => v == true
                                ? chosen.add(t.id)
                                : chosen.remove(t.id),
                          ),
                        ),
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _run(
      () => learn.repo.updateRowBy(
        table: 'chat_groups',
        column: 'id',
        key: g.id,
        values: {'teacher_ids': chosen.toList()},
      ),
    );
  }

  Future<void> confirmDelete(EpsChatGroup g) async {
    final learn = LearnScope.read(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف المجموعة؟'),
        content: const Text(
          'تُحذف رسائل هذه المجموعة واشتراكاتها نهائياً، ولا يمكن التراجع.',
        ),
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
    if (ok == true) await _run(() => learn.repo.deleteChatGroup(g.id));
  }

  Future<void> editText(
    String title,
    String current,
    Future<void> Function(String value) onSave, {
    bool number = false,
  }) async {
    final ctl = TextEditingController(text: current);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctl,
          keyboardType: number ? TextInputType.number : TextInputType.text,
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
    );
    if (ok == true) await _run(() => onSave(ctl.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final learn = LearnScope.of(context);
    final groups = learn.chatGroups;
    final bySubject = <String, List<EpsChatGroup>>{};
    for (final g in groups) {
      bySubject.putIfAbsent(g.subjectId, () => []).add(g);
    }
    return EpsPage(
      title: 'إدارة المجموعات',
      action: EpsIconButton(
        icon: Icons.add_rounded,
        tooltip: 'مجموعة جديدة',
        onTap: addGroup,
      ),
      children: [
        const Text(
          'أضف المجموعات لكل مادة، وسمّها، وحدد سعرها. أخفِ المجموعة لتختفي عن الطلاب، أو اقفلها لتمنع الكتابة فيها.',
          style: TextStyle(fontSize: 10, color: Eps.muted),
        ),
        const SizedBox(height: 12),
        EpsPrimaryButton(
          label: '+ إضافة مجموعة جديدة',
          icon: Icons.add_rounded,
          onPressed: busy ? null : addGroup,
        ),
        const SizedBox(height: 12),
        if (groups.isEmpty)
          const Text(
            'لا توجد مجموعات بعد. اضغط (+) لإضافة أول مجموعة.',
            style: TextStyle(fontSize: 10, color: Eps.muted),
          ),
        for (final entry in bySubject.entries) ...[
          Builder(
            builder: (context) {
              final subject = subjectById(entry.key);
              final teacherName = teachers
                  .where((t) => t.id == subject?.teacherId)
                  .firstOrNull
                  ?.name;
              return Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            subject?.displayName ?? 'مادة',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            'الكلية: ${subject?.faculty.isNotEmpty == true ? subject!.faculty : 'غير مربوطة'} • الأستاذ: ${teacherName ?? 'غير مربوط'}',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Eps.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (subject != null) ...[
                      TextButton.icon(
                        onPressed: busy ? null : () => linkFaculty(subject),
                        icon: const Icon(
                          Icons.account_balance_rounded,
                          size: 16,
                        ),
                        label: const Text(
                          'ربط الكلية',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: busy ? null : () => linkTeacher(subject),
                        icon: const Icon(Icons.link_rounded, size: 16),
                        label: const Text(
                          'ربط الأستاذ',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          for (final g in entry.value)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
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
                    g.name.isNotEmpty ? g.name : 'بلا اسم',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    g.price > 0
                        ? '${formatMru(g.price)} MRU / شهر'
                        : 'بلا سعر، غير متاحة للبيع',
                    style: const TextStyle(fontSize: 10, color: Eps.muted),
                  ),
                  Text(
                    g.teacherIds.isEmpty
                        ? 'الأساتذة: لا أحد بعد'
                        : 'الأساتذة (${g.teacherIds.length}): ${[for (final id in g.teacherIds) teachers.where((t) => t.id == id).firstOrNull?.name ?? '؟'].join('، ')}',
                    style: const TextStyle(fontSize: 10, color: Eps.blue),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 4,
                    children: [
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => editText('اسم المجموعة', g.name, (v) async {
                                await learn.repo.updateChatGroup(g.id, name: v);
                              }),
                        child: const Text('الاسم'),
                      ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => editText(
                                'سعر الاشتراك (MRU)',
                                '${g.price}',
                                (v) async {
                                  await learn.repo.updateChatGroup(
                                    g.id,
                                    price: int.tryParse(v) ?? 0,
                                  );
                                },
                                number: true,
                              ),
                        child: const Text('السعر'),
                      ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => _run(
                                () => learn.repo.setChatLocked(g.id, !g.locked),
                              ),
                        child: Text(g.locked ? 'فتح الكتابة' : 'قفل الكتابة'),
                      ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => _run(
                                () => learn.repo.setChatGroupActive(
                                  g.id,
                                  !g.active,
                                ),
                              ),
                        child: Text(
                          g.active ? 'تعليق المجموعة' : 'إلغاء التعليق',
                        ),
                      ),
                      TextButton.icon(
                        onPressed: busy ? null : () => linkGroupTeachers(g),
                        icon: const Icon(
                          Icons.person_add_alt_1_rounded,
                          size: 16,
                        ),
                        label: const Text('الأساتذة'),
                      ),
                      TextButton(
                        onPressed: busy ? null : () => confirmDelete(g),
                        child: const Text(
                          'حذف',
                          style: TextStyle(color: Eps.red),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
