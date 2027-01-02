part of '../main.dart';

// Admin console (Figma: admin). Sidebar on wide screens, drawer on phones.

const _adminNavy = Color(0xFF14204D);

enum _FieldKind { text, multiline, number, toggle, choice, dateTime, file }

class _Field {
  const _Field(
    this.key,
    this.label, {
    this.kind = _FieldKind.text,
    this.options = const {},
    this.required = false,
  });

  final String key;
  final String label;
  final _FieldKind kind;

  /// value → label, for [_FieldKind.choice].
  final Map<String, String> options;
  final bool required;
}

/// Generic create/edit dialog driven by a list of fields.
Future<Map<String, dynamic>?> _editDialog(
  BuildContext context, {
  required String title,
  required List<_Field> fields,
  Map<String, dynamic> initial = const {},
}) {
  final values = Map<String, dynamic>.from(initial);
  final controllers = {
    for (final f in fields)
      if (f.kind == _FieldKind.text ||
          f.kind == _FieldKind.multiline ||
          f.kind == _FieldKind.number ||
          f.kind == _FieldKind.file)
        f.key: TextEditingController(text: '${initial[f.key] ?? ''}'),
  };
  var uploading = '';
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(title, style: const TextStyle(fontSize: 16)),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final f in fields)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: switch (f.kind) {
                      _FieldKind.toggle => SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          f.label,
                          style: const TextStyle(fontSize: 13),
                        ),
                        value: values[f.key] == true,
                        onChanged: (v) => setState(() => values[f.key] = v),
                      ),
                      _FieldKind.choice => DropdownButtonFormField<String>(
                        initialValue: f.options.containsKey(values[f.key])
                            ? values[f.key] as String
                            : null,
                        decoration: InputDecoration(labelText: f.label),
                        items: [
                          for (final e in f.options.entries)
                            DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ),
                        ],
                        onChanged: (v) => values[f.key] = v,
                      ),
                      _FieldKind.dateTime => OutlinedButton.icon(
                        icon: const Icon(Icons.event_outlined),
                        label: Text(
                          values[f.key] == null
                              ? f.label
                              : '${f.label}: ${DateTime.tryParse('${values[f.key]}')?.toLocal().toString().substring(0, 16) ?? ''}',
                        ),
                        onPressed: () async {
                          final now =
                              DateTime.tryParse(
                                '${values[f.key]}',
                              )?.toLocal() ??
                              DateTime.now();
                          final d = await showDatePicker(
                            context: context,
                            initialDate: now,
                            firstDate: DateTime(now.year - 1),
                            lastDate: DateTime(now.year + 2),
                          );
                          if (d == null || !context.mounted) {
                            return;
                          }
                          final t = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay.fromDateTime(now),
                          );
                          if (t == null) {
                            return;
                          }
                          setState(
                            () => values[f.key] = DateTime(
                              d.year,
                              d.month,
                              d.day,
                              t.hour,
                              t.minute,
                            ).toUtc().toIso8601String(),
                          );
                        },
                      ),
                      // A link typed in, or a PDF uploaded to storage.
                      _FieldKind.file => TextField(
                        controller: controllers[f.key],
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText: f.label,
                          hintText: 'الصق رابطاً أو ارفع ملفاً',
                          suffixIcon: uploading == f.key
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : TextButton.icon(
                                  icon: const Icon(
                                    Icons.upload_file_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('رفع ملف'),
                                  onPressed: uploading.isNotEmpty
                                      ? null
                                      : () async {
                                          final picked =
                                              await NativeFilePicker.pickPdfOrImage();
                                          if (picked == null ||
                                              !context.mounted) {
                                            return;
                                          }
                                          final repo = LearnScope.read(
                                            context,
                                          ).repo;
                                          setState(() => uploading = f.key);
                                          try {
                                            final bytes =
                                                NativeFilePicker.webFiles[picked
                                                    .path] ??
                                                await File(
                                                  picked.path,
                                                ).readAsBytes();
                                            if (bytes.length >
                                                10 * 1024 * 1024) {
                                              throw Exception(
                                                'حجم الملف أكبر من 10 ميغابايت',
                                              );
                                            }
                                            final url = await repo
                                                .uploadExamFile(
                                                  bytes,
                                                  'admin/${f.key}',
                                                )
                                                .timeout(
                                                  const Duration(minutes: 3),
                                                );
                                            controllers[f.key]!.text = url;
                                            controllers['size_text']?.text =
                                                '${(bytes.length / 1048576).toStringAsFixed(1)} MB';
                                          } on Object catch (e) {
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    'تعذر رفع الملف: ${friendlyApiError(e)}',
                                                  ),
                                                ),
                                              );
                                            }
                                          } finally {
                                            if (context.mounted) {
                                              setState(() => uploading = '');
                                            }
                                          }
                                        },
                                ),
                        ),
                      ),
                      _ => TextField(
                        controller: controllers[f.key],
                        maxLines: f.kind == _FieldKind.multiline ? 4 : 1,
                        keyboardType: f.kind == _FieldKind.number
                            ? TextInputType.number
                            : null,
                        decoration: InputDecoration(labelText: f.label),
                      ),
                    },
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              for (final f in fields) {
                final c = controllers[f.key];
                if (c != null) {
                  values[f.key] = f.kind == _FieldKind.number
                      ? int.tryParse(c.text.trim()) ?? 0
                      : c.text.trim();
                }
                if (f.required && '${values[f.key] ?? ''}'.isEmpty) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text('${f.label} مطلوب')));
                  return;
                }
              }
              Navigator.pop(context, values);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    ),
  );
}

class AdminConsole extends StatefulWidget {
  const AdminConsole({super.key});

  @override
  State<AdminConsole> createState() => _AdminConsoleState();
}

class _AdminConsoleState extends State<AdminConsole> {
  int section = 0;
  bool loading = true;

  /// Fresh data is loading while the saved copy is already on screen.
  bool refreshing = false;

  /// The search box on top of every list page: rows whose title or details
  /// do not contain it are hidden.
  String query = '';
  final _search = TextEditingController();

  DateTime? _lastRefresh;

  /// Another page may have added something (a teacher, a subject…): reload
  /// behind the screen when the admin moves to another page or tab, at most
  /// every 15 seconds, so every page shows the same, current data.
  void refreshOnNavigate() {
    final now = DateTime.now();
    if (_lastRefresh != null &&
        now.difference(_lastRefresh!) < const Duration(seconds: 15)) {
      return;
    }
    _lastRefresh = now;
    if (!loading && !refreshing) unawaited(load());
    _loadAppData();
  }

  /// The pages that read the app data (groups, subjects, teachers, request
  /// titles) need it loaded for the admin account too; it was loaded only
  /// for students, so those pages showed «مادة», «؟» and empty lists.
  void _loadAppData() {
    final learn = LearnScope.read(context);
    final id = learn.userId ?? StoreScope.of(context).currentUser?.id;
    if (id != null && !learn.loading) unawaited(learn.load(id));
  }

  /// New (pending) requests of one table loaded by the console.
  int pendingOf(String key) =>
      rows(key).where((r) => r['status'] == 'pending').length;

  /// Subject payments (one per receipt) and section packages waiting.
  int pendingLectures() {
    final batches = {
      for (final s in rows('subs'))
        if (s['status'] == 'pending')
          '${s['student_id']}|${'${s['request_ref'] ?? ''}'.startsWith('EPS-') ? '${s['created_at']}'.split('.').first : s['request_ref']}',
    };
    return batches.length + pendingOf('feature_subs');
  }

  /// Everything waiting for the admin, for the menu badge.
  int get pendingAll =>
      pendingLectures() + pendingOf('group_subs') + pendingOf('assistant_subs');

  bool _matches(String text) {
    final q = query.trim().toLowerCase();
    return q.isEmpty || text.toLowerCase().contains(q);
  }

  String? error;
  final data = <String, List<Map<String, dynamic>>>{};

  static const _cacheKey = 'admin_console_cache_v1';

  /// The last loaded data, so the panel opens at once and refreshes behind.
  Future<void> _restoreCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null || raw.isEmpty || !mounted) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map || data.isNotEmpty) return;
      setState(() {
        for (final e in decoded.entries) {
          final v = e.value;
          if (v is List) {
            data['${e.key}'] = v
                .whereType<Map>()
                .map(Map<String, dynamic>.from)
                .toList();
          }
        }
        if (data.isNotEmpty) loading = false;
      });
    } on Object {
      // No saved copy: the panel loads as before.
    }
  }

  /// Saves what was loaded, without big values (receipt photos, files), so
  /// the copy stays small enough for the phone and the browser.
  Future<void> _saveCache() async {
    try {
      Object? slim(Object? v) {
        if (v is String) return v.length > 1500 ? '' : v;
        if (v is Map) {
          return {
            for (final e in v.entries)
              // Never keep passwords or device secrets on the device.
              if (!const {
                'password',
                'password_reset_code',
                'push_token',
                'active_device_id',
              }.contains('${e.key}'))
                '${e.key}': slim(e.value),
          };
        }
        if (v is List) return [for (final x in v) slim(x)];
        return v;
      }

      final copy = <String, Object?>{
        for (final e in data.entries) e.key: slim(e.value),
      };
      final text = jsonEncode(copy);
      // Browsers keep about 5 MB per site: skip a copy that would not fit.
      if (text.length > 3500000) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, text);
    } on Object {
      // A missing copy only means a slower next start.
    }
  }

  /// Every page of the admin menu, once each. The menu groups below and the
  /// page switch use these labels, so the order can change freely.
  static const sections = [
    ('نظرة عامة', Icons.dashboard_outlined),
    // الدفع والاشتراكات
    ('طلبات الدفع', Icons.credit_card_outlined),
    ('المشتركون', Icons.card_membership_rounded),
    ('المواد والمشتركون', Icons.menu_book_rounded),
    ('التقارير المالية', Icons.query_stats_rounded),
    ('كل الأسعار', Icons.price_change_outlined),
    ('طرق الدفع', Icons.account_balance_wallet_outlined),
    ('المصاريف', Icons.payments_outlined),
    // الطلاب
    ('حسابات الطلاب', Icons.school_outlined),
    ('تسجيل الطلاب', Icons.how_to_reg_rounded),
    ('الطلاب الحضوريون', Icons.groups_rounded),
    ('ملفات الطلاب', Icons.folder_shared_outlined),
    ('تقييمات الطلاب', Icons.star_outline_rounded),
    // المجموعات والتواصل
    ('إدارة المجموعات', Icons.groups_2_rounded),
    ('مجموعات الدردشة', Icons.forum_outlined),
    ('الإعلانات', Icons.campaign_outlined),
    ('الرسائل اليومية', Icons.notifications_active_outlined),
    // التعليم والمحتوى
    ('المواد', Icons.menu_book_outlined),
    ('الأساتذة', Icons.group_outlined),
    ('الدروس', Icons.videocam_outlined),
    ('البث المباشر', Icons.sensors_rounded),
    ('الاختبارات', Icons.sports_esports_outlined),
    ('ملفات المواد', Icons.description_outlined),
    ('الأقسام', Icons.category_outlined),
    // الإعدادات
    ('الذكاء الاصطناعي', Icons.smart_toy_outlined),
    ('إعدادات التطبيق', Icons.tune_rounded),
    ('صلاحيات الإدارة', Icons.admin_panel_settings_outlined),
  ];

  static int indexOf(String label) => sections.indexWhere((s) => s.$1 == label);

  /// The only pages a marketer (sales team) account sees.
  static const marketerSections = {'طلبات الدفع'};

  bool get isMarketer =>
      StoreScope.of(context).currentUser?.adminType == AdminType.marketer;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  LearnRepository get repo => LearnScope.read(context).repo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _loadAppData();
      await _restoreCache();
      await load();
    });
  }

  Future<void> load() async {
    if (!LearnScope.read(context).enabled) {
      setState(() {
        loading = false;
        error = 'الخادم غير متصل';
      });
      return;
    }
    // With the saved copy on screen, refresh behind it instead of a spinner.
    setState(() {
      if (data.isEmpty) {
        loading = true;
      } else {
        refreshing = true;
      }
    });
    try {
      final c = repo.client;
      List<Map<String, dynamic>> list(Object? v) => v is List
          ? v.whereType<Map>().map(Map<String, dynamic>.from).toList()
          : <Map<String, dynamic>>[];
      final r = await Future.wait<Object?>([
        c.from('subjects').select().order('sort_order'),
        c.from('users').select().eq('role', 'teacher').order('created_at'),
        c.from('lessons').select().order('created_at', ascending: false),
        c.from('live_sessions').select().order('starts_at', ascending: false),
        // Receipts are large images: they are fetched one at a time on demand.
        c
            .from('subject_subscriptions')
            .select(
              'id,request_ref,student_id,subject_id,plan_code,access,amount,'
              'payment_method_id,transaction_ref,status,rejection_reason,'
              'starts_at,expires_at,created_at,reviewed_at',
            )
            .order('created_at', ascending: false),
        c
            .from('users')
            .select()
            .eq('role', 'student')
            .order('created_at', ascending: false),
        c
            .from('quizzes')
            .select('*, quiz_questions(id)')
            .order('created_at', ascending: false),
        c.from('pdf_resources').select().order('created_at', ascending: false),
        c.from('announcements').select().order('created_at', ascending: false),
        c.from('courses').select().order('created_at'),
        c.from('plans').select().order('sort_order'),
        c.from('student_files').select().order('created_at', ascending: false),
        c.from('faculties').select().order('created_at'),
      ]).timeout(const Duration(seconds: 45));
      universityResultsUrl = await repo.setting(
        'universityResultsUrl',
        fallback: LearnStore.defaultUniversityResultsUrl,
      );
      setState(() {
        data
          ..['subjects'] = list(r[0])
          ..['teachers'] = list(r[1])
          ..['lessons'] = list(r[2])
          ..['live'] = list(r[3])
          ..['subs'] = list(r[4])
          ..['students'] = list(r[5])
          ..['quizzes'] = list(r[6])
          ..['pdfs'] = list(r[7])
          ..['announcements'] = list(r[8])
          ..['courses'] = list(r[9])
          ..['plans'] = list(r[10])
          ..['student_files'] = list(r[11])
          ..['faculties'] = list(r[12]);
        loading = false;
        refreshing = false;
        error = null;
      });
      unawaited(loadOverviewExtras().then((_) => _saveCache()));
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        loading = false;
        refreshing = false;
        // The saved copy stays on screen when the refresh fails.
        if (data.isEmpty) {
          error = 'تأخر الخادم في الرد. تحقق من الإنترنت ثم أعد المحاولة.';
        }
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        refreshing = false;
        if (data.isEmpty) error = friendlyApiError(e);
      });
    }
  }

  /// A page shown inside the content area. Its own pushes stay there too,
  /// so the menu stays visible.
  Widget embedded(String key, Widget page) => ClipRect(
    child: Navigator(
      key: ValueKey('admin-page-$key'),
      onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => page),
    ),
  );

  /// A list of rows from this console's data, with pull to refresh.
  Widget listPage(List<Widget> children, {bool search = true}) =>
      RefreshIndicator(
        onRefresh: load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
          children: [
            if (search)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: 'ابحث بالاسم أو الهاتف أو أي معلومة',
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => setState(() {
                              query = '';
                              _search.clear();
                            }),
                          ),
                  ),
                  onChanged: (v) => setState(() => query = v),
                ),
              ),
            ...children,
          ],
        ),
      );

  /// Several parts of one menu item, as tabs.
  Widget tabs(String key, List<(String, Widget)> parts) => DefaultTabController(
    key: ValueKey('admin-tabs-$key'),
    length: parts.length,
    child: Column(
      children: [
        TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: Eps.blue,
          unselectedLabelColor: Eps.muted,
          indicatorColor: Eps.blue,
          onTap: (_) => refreshOnNavigate(),
          tabs: [for (final p in parts) Tab(text: p.$1)],
        ),
        Expanded(child: TabBarView(children: [for (final p in parts) p.$2])),
      ],
    ),
  );

  /// The content of a menu item, matched by its label so the page always
  /// fits the item pressed whatever the menu order. Items that are a page of
  /// their own open directly, with no extra button to press.
  Widget sectionBody(String label, bool wide) => switch (label) {
    'نظرة عامة' => listPage(overview(wide), search: false),
    'المواد' => listPage(subjects()),
    'الأساتذة' => tabs(label, [
      ('حسابات الأساتذة', embedded('teachers', const AdminTeachersPage())),
      ('الملف الذي يراه الطلاب', listPage(teachers())),
    ]),
    'الدروس' => listPage(lessons()),
    'البث المباشر' => listPage(live()),
    'طلبات الدفع' => tabs(label, [
      (
        'دفع المحاضرات (${pendingLectures()})',
        listPage([...payments(), const AdminPaymentRequests(only: 'features')]),
      ),
      (
        'دفع المجموعات (${pendingOf('group_subs')})',
        embedded('group-requests', const AdminPaymentRequests(only: 'groups')),
      ),
      (
        'المساعد الذكي (${pendingOf('assistant_subs')})',
        embedded('assistant-requests', const AssistantRequestsAdmin()),
      ),
    ]),
    'كل الأسعار' => tabs(label, [
      ('الأسعار', embedded('prices', const AdminAllPrices())),
      ('خطط الاشتراك', listPage(plans())),
    ]),
    'المشتركون' => embedded(label, const AdminSubscribersPage()),
    'المواد والمشتركون' => embedded(label, const AdminSubjectsReport()),
    'التقارير المالية' => embedded(label, const AdminFinanceReport()),
    'طرق الدفع' => embedded(label, const AdminPaymentSettingsPage()),
    'المصاريف' => embedded(label, const AdminExpensesPage()),
    'إعدادات التطبيق' => embedded(label, const AdminAppSettings()),
    'صلاحيات الإدارة' =>
      StoreScope.of(context).currentAdminIsDeveloper
          ? embedded(label, const AdminAccessPage())
          : listPage(const [
              Text(
                'هذه الصفحة متاحة لحساب المطوّر فقط.',
                style: TextStyle(color: Eps.muted),
              ),
            ]),
    'حسابات الطلاب' => tabs(label, [
      ('الحسابات', listPage(students())),
      (
        'الأرصدة والاشتراكات',
        AdminStudentBalances(
          students: rows('students'),
          subs: rows('subs'),
          embedded: true,
        ),
      ),
    ]),
    'الاختبارات' => listPage(quizzes()),
    'ملفات المواد' => tabs(label, [
      ('المرفقات', embedded('attachments', const AdminAttachments())),
      ('ملفات PDF العامة', listPage(pdfs())),
    ]),
    'الإعلانات' => listPage(announcements()),
    'الرسائل اليومية' => embedded(label, const AdminDailyPushPage()),
    'ملفات الطلاب' => listPage(studentFilesReview()),
    'الذكاء الاصطناعي' => embedded(label, const AdminAiOps()),
    'الأقسام' => embedded(label, const AdminSections()),
    'مجموعات الدردشة' => embedded(label, const ChatListScreen()),
    'تقييمات الطلاب' => embedded(label, const AdminReviews()),
    'إدارة المجموعات' => embedded(label, const AdminGroups()),
    'تسجيل الطلاب' => embedded(label, const AdminRegistrationsPage()),
    'الطلاب الحضوريون' => embedded(label, const AdminCenterStudentsPage()),
    _ => listPage(overview(wide), search: false),
  };

  List<Map<String, dynamic>> rows(String key) => data[key] ?? const [];

  /// What the overview needs beyond the main load. Each table is loaded on its
  /// own so a missing one (e.g. expenses before its migration) hides only its
  /// part of the page.
  Future<void> loadOverviewExtras() async {
    final c = repo.client;
    Future<List<Map<String, dynamic>>> get(
      Future<Object?> Function() query,
    ) async {
      try {
        final v = await query();
        return v is List
            ? v.whereType<Map>().map(Map<String, dynamic>.from).toList()
            : <Map<String, dynamic>>[];
      } on Object {
        return <Map<String, dynamic>>[];
      }
    }

    final r = await Future.wait([
      get(() => c.from('center_students').select().order('name')),
      get(
        () => c
            .from('center_payments')
            .select()
            .order('paid_at', ascending: false),
      ),
      get(
        () => c
            .from('group_subscriptions')
            .select(
              'id,student_id,group_id,amount,status,expires_at,reviewed_at,created_at',
            ),
      ),
      get(() => c.from('chat_groups').select('id,name,subject_id')),
      get(
        () => c
            .from('section_feature_subscriptions')
            .select(
              'id,student_id,course_id,feature,amount,status,expires_at,reviewed_at,created_at',
            ),
      ),
      get(
        () => c.from('expenses').select().order('spent_at', ascending: false),
      ),
      get(() => c.from('assistant_subscriptions').select('id,status')),
    ]);
    if (!mounted) return;
    setState(() {
      data
        ..['center_students'] = r[0]
        ..['center_payments'] = r[1]
        ..['group_subs'] = r[2]
        ..['groups'] = r[3]
        ..['feature_subs'] = r[4]
        ..['expenses'] = r[5]
        ..['assistant_subs'] = r[6];
    });
  }

  String universityResultsUrl = LearnStore.defaultUniversityResultsUrl;

  Map<String, String> get subjectOptions => {
    for (final s in rows('subjects')) '${s['id']}': '${s['name']}',
  };

  Map<String, String> get teacherOptions => {
    for (final t in rows('teachers')) '${t['id']}': '${t['name']}',
  };

  String subjectName(Object? id) => subjectOptions['$id'] ?? '';

  Future<void> run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(done)));
      }
      await load();
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('خطأ: $e')));
      }
    }
  }

  Future<void> confirmDelete(String table, Object? id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: const Text('هل تريد حذف هذا العنصر نهائياً؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Eps.red),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await run(() => repo.delete(table, '$id'), 'تم الحذف');
    }
  }

  Future<void> edit(
    String table,
    String title,
    List<_Field> fields, {
    Map<String, dynamic>? row,
    Map<String, dynamic> defaults = const {},
  }) async {
    final values = await _editDialog(
      context,
      title: title,
      fields: fields,
      initial: row ?? defaults,
    );
    if (values == null) {
      return;
    }
    final payload = {for (final f in fields) f.key: values[f.key]};
    await run(
      () => row == null
          ? repo.insert(table, {...defaults, ...payload})
          : repo.update(table, '${row['id']}', payload),
      'تم الحفظ وتحديث تطبيق الطلاب',
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final marketer = isMarketer;
    // A marketer never reaches any other page.
    if (marketer && !marketerSections.contains(sections[section].$1)) {
      section = indexOf('طلبات الدفع');
    }
    final pending = pendingAll;
    final sidebar = _Sidebar(
      index: section,
      pending: pending,
      marketer: marketer,
      onSelect: (i) {
        setState(() {
          section = i;
          // Each page starts with an empty search.
          query = '';
          _search.clear();
        });
        refreshOnNavigate();
        if (!wide) {
          Navigator.of(context).maybePop();
        }
      },
    );
    final user = StoreScope.of(context).currentUser!;
    final content = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
          child: Row(
            children: [
              // Back to the dashboard (overview) from any other section.
              if (section != 0 && !marketer)
                IconButton(
                  tooltip: 'رجوع',
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: () => setState(() {
                    section = 0;
                    query = '';
                    _search.clear();
                  }),
                ),
              if (!wide)
                Builder(
                  builder: (c) => IconButton(
                    icon: const Icon(Icons.menu_rounded),
                    onPressed: () => Scaffold.of(c).openDrawer(),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'لوحة التحكم',
                      style: TextStyle(fontSize: 9, color: Eps.muted),
                    ),
                    Text(
                      sections[section].$1,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 21, color: Eps.ink),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'تحديث',
                onPressed: load,
                icon: const Icon(Icons.refresh_rounded),
              ),
              const SizedBox(width: 8),
              if (wide)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      user.name,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      user.phone,
                      style: const TextStyle(fontSize: 8, color: Eps.muted),
                    ),
                  ],
                ),
              const SizedBox(width: 8),
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Eps.blue,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  firstLetter(user.name),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: refreshing
              ? const LinearProgressIndicator(minHeight: 2)
              : const Divider(height: 1),
        ),
        Expanded(
          child: loading
              ? const Center(child: EpsLogoLoader())
              : error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Eps.red),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: load,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('إعادة المحاولة'),
                      ),
                    ],
                  ),
                )
              : sectionBody(sections[section].$1, wide),
        ),
      ],
    );
    return Scaffold(
      backgroundColor: Eps.bg,
      drawer: wide ? null : Drawer(backgroundColor: _adminNavy, child: sidebar),
      body: SafeArea(
        child: Row(
          children: [
            if (wide) SizedBox(width: 235, child: sidebar),
            Expanded(child: content),
          ],
        ),
      ),
    );
  }

  // Sections -------------------------------------------------------------

  /// A stat card that opens its detail page when tapped.
  Widget _tappableCard(
    BuildContext context,
    Widget card,
    Widget Function() page,
  ) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => pushPage(context, page()),
    child: card,
  );

  List<Widget> overview(bool wide) => [
    const AdminOnlineStudents(),
    AdminOverview(rows: rows, wide: wide, onAddExpense: addExpense),
    // The other admin tools, grouped, on the first screen.
    const SizedBox(height: 22),
  ];

  Future<void> addExpense() async {
    final values = await _editDialog(
      context,
      title: 'مصروف جديد',
      fields: const [
        _Field('label', 'البيان (مثال: كهرباء، أجرة أستاذ)', required: true),
        _Field(
          'amount',
          'المبلغ (MRU)',
          kind: _FieldKind.number,
          required: true,
        ),
        _Field('spent_at', 'التاريخ', kind: _FieldKind.dateTime),
      ],
      initial: {'spent_at': DateTime.now().toUtc().toIso8601String()},
    );
    if (values == null) return;
    await run(() async {
      await repo.client.from('expenses').insert({
        'label': values['label'],
        'amount': values['amount'],
        'spent_at': values['spent_at'],
      });
    }, 'تمت إضافة المصروف');
  }

  Widget addButton(String label, VoidCallback onTap) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: FilledButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.add_rounded, size: 18),
        label: Text(label),
      ),
    ),
  );

  Widget rowTile({
    required String title,
    String subtitle = '',
    Widget? leading,
    List<Widget> badges = const [],
    VoidCallback? onEdit,
    VoidCallback? onDelete,
    List<Widget> extra = const [],
  }) => !_matches('$title $subtitle')
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: FlatCard(
            shadow: false,
            radius: 14,
            child: Row(
              children: [
                if (leading != null) ...[leading, const SizedBox(width: 10)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          for (final b in badges) ...[
                            const SizedBox(width: 6),
                            b,
                          ],
                        ],
                      ),
                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          style: const TextStyle(fontSize: 8, color: Eps.muted),
                        ),
                    ],
                  ),
                ),
                ...extra,
                if (onEdit != null)
                  IconButton(
                    tooltip: 'تعديل',
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 19),
                  ),
                if (onDelete != null)
                  IconButton(
                    tooltip: 'حذف',
                    onPressed: onDelete,
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 19,
                      color: Eps.red,
                    ),
                  ),
              ],
            ),
          ),
        );

  List<_Field> get subjectFields => [
    const _Field('name', 'اسم المادة', required: true),
    const _Field('name_fr', 'الاسم الظاهر للطلاب (يتبع اسم المادة عند تغييره)'),
    const _Field(
      'group_price',
      'سعر المجموعة فقط (MRU / شهر)',
      kind: _FieldKind.number,
    ),
    const _Field('icon', 'الرمز (مثل ∑ أو </>)'),
    const _Field('color', 'لون البطاقة (#DBEAFE)'),
    const _Field('faculty', 'الكلية'),
    const _Field('level', 'المستوى (L1، L2…)'),
    const _Field(
      'monthly_price',
      'سعر الاشتراك السنوي (MRU)',
      kind: _FieldKind.number,
    ),
    const _Field('discount', 'الخصم %', kind: _FieldKind.number),
    _Field(
      'teacher_id',
      'الأستاذ',
      kind: _FieldKind.choice,
      options: teacherOptions,
    ),
    _Field(
      'course_id',
      'القسم',
      kind: _FieldKind.choice,
      options: {for (final c in rows('courses')) '${c['id']}': '${c['title']}'},
    ),
    const _Field('description', 'الوصف', kind: _FieldKind.multiline),
    const _Field('sort_order', 'الترتيب', kind: _FieldKind.number),
    const _Field('is_active', 'مفعلة', kind: _FieldKind.toggle),
  ];

  List<Widget> subjects() => [
    addButton(
      'إضافة مادة',
      () => edit(
        'subjects',
        'مادة جديدة',
        subjectFields,
        defaults: {'is_active': true, 'icon': '∑', 'color': '#DBEAFE'},
      ),
    ),
    for (final s in rows('subjects'))
      rowTile(
        leading: SubjectMark(
          subject: EpsSubject.fromRow(s),
          size: 40,
          fontSize: 16,
        ),
        title: '${s['name']}',
        subtitle: [
          if ('${s['level']}'.isNotEmpty) '${s['level']}',
          if ('${s['faculty']}'.isNotEmpty) '${s['faculty']}',
          'MRU ${formatMru((s['monthly_price'] as num?)?.toInt() ?? 0)} / شهر',
          teacherOptions['${s['teacher_id']}'] ?? 'بدون أستاذ',
        ].join(' • '),
        badges: [
          if (s['is_active'] == false)
            const EpsBadge('معطلة', tone: EpsTone.gray),
        ],
        onEdit: () => edit('subjects', 'تعديل المادة', subjectFields, row: s),
        onDelete: () => confirmDelete('subjects', s['id']),
      ),
  ];

  List<Widget> teachers() {
    const fields = [
      _Field('name', 'الاسم', required: true),
      _Field('specialty', 'التخصص'),
      _Field('bio', 'نبذة', kind: _FieldKind.multiline),
      _Field('years_experience', 'سنوات الخبرة', kind: _FieldKind.number),
      _Field('rating', 'التقييم (0-5)'),
      _Field('avatar_url', 'رابط الصورة'),
    ];
    return [
      addButton('إضافة أستاذ', () async {
        final values = await _editDialog(
          context,
          title: 'أستاذ جديد',
          fields: const [
            _Field('name', 'الاسم', required: true),
            _Field('phone', 'رقم الهاتف', required: true),
            _Field('password', 'كلمة المرور', required: true),
            ...[
              _Field('specialty', 'التخصص'),
              _Field('bio', 'نبذة', kind: _FieldKind.multiline),
              _Field(
                'years_experience',
                'سنوات الخبرة',
                kind: _FieldKind.number,
              ),
            ],
          ],
        );
        if (values != null) {
          await run(
            () => repo.insert('users', {
              ...values,
              'role': 'teacher',
              'status': 'active',
            }),
            'تمت إضافة الأستاذ',
          );
        }
      }),
      for (final t in rows('teachers'))
        rowTile(
          leading: CircleAvatar(
            backgroundColor: const Color(0xFFF1C887),
            child: Text(
              firstLetter('${t['name']}'),
              style: const TextStyle(color: Eps.ink),
            ),
          ),
          title: '${t['name']}',
          subtitle: [
            if ('${t['specialty'] ?? ''}'.isNotEmpty) '${t['specialty']}',
            '${t['years_experience'] ?? 0} سنوات خبرة',
            '★ ${t['rating'] ?? 0}',
            '${t['phone']}',
          ].join(' • '),
          onEdit: () async {
            final values = await _editDialog(
              context,
              title: 'تعديل الأستاذ',
              fields: fields,
              initial: {...t, 'rating': '${t['rating'] ?? 0}'},
            );
            if (values != null) {
              await run(
                () => repo.update('users', '${t['id']}', {
                  for (final f in fields) f.key: values[f.key],
                  'rating': double.tryParse('${values['rating']}') ?? 0,
                }),
                'تم الحفظ',
              );
            }
          },
        ),
    ];
  }

  List<_Field> get lessonFields => [
    const _Field('title', 'عنوان الدرس', required: true),
    _Field(
      'subject_id',
      'المادة',
      kind: _FieldKind.choice,
      options: subjectOptions,
      required: true,
    ),
    const _Field('unit', 'الوحدة'),
    const _Field('url', 'رابط الفيديو'),
    const _Field('duration', 'المدة (08:12)'),
    const _Field('pdf_url', 'ملخص الدرس PDF', kind: _FieldKind.file),
    const _Field(
      'exercises_url',
      'التمارين المحلولة PDF',
      kind: _FieldKind.file,
    ),
    const _Field('description', 'الشرح', kind: _FieldKind.multiline),
    const _Field('key_idea', 'الفكرة الأساسية', kind: _FieldKind.multiline),
    const _Field('example', 'مثال تطبيقي (معادلة)'),
    const _Field('sort_order', 'الترتيب', kind: _FieldKind.number),
    const _Field('is_free', 'درس مجاني', kind: _FieldKind.toggle),
    const _Field('is_published', 'منشور', kind: _FieldKind.toggle),
  ];

  Map<String, dynamic> lessonDefaults(Map<String, dynamic> values) {
    final subject = rows(
      'subjects',
    ).where((s) => '${s['id']}' == '${values['subject_id']}').firstOrNull;
    return {
      'subject': subject?['name'] ?? '',
      'course_id': subject?['course_id'],
    };
  }

  List<Widget> lessons() => [
    addButton('إضافة درس', () async {
      final values = await _editDialog(
        context,
        title: 'درس جديد',
        fields: lessonFields,
        initial: {'is_published': true},
      );
      if (values != null) {
        await run(
          () => repo.insert('lessons', {...values, ...lessonDefaults(values)}),
          'تم نشر الدرس',
        );
      }
    }),
    // Lessons grouped by section (course), then the ones without a section.
    for (final c in rows('courses')) ...[
      _lessonGroupHeader('${c['title']}'),
      for (final l in rows('lessons'))
        if (_lessonCourseId(l) == '${c['id']}') lessonRow(l),
    ],
    if (rows('lessons').any(
      (l) => !rows('courses').any((c) => '${c['id']}' == _lessonCourseId(l)),
    )) ...[
      _lessonGroupHeader('بدون قسم'),
      for (final l in rows('lessons'))
        if (!rows('courses').any((c) => '${c['id']}' == _lessonCourseId(l)))
          lessonRow(l),
    ],
  ];

  /// The section (course) of a lesson: its own course, else its subject's.
  String _lessonCourseId(Map<String, dynamic> l) {
    final own = '${l['course_id'] ?? ''}';
    if (own.isNotEmpty) return own;
    final subject = rows(
      'subjects',
    ).where((s) => '${s['id']}' == '${l['subject_id']}').firstOrNull;
    return '${subject?['course_id'] ?? ''}';
  }

  Widget _lessonGroupHeader(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
    child: Text(
      title,
      style: const TextStyle(
        fontWeight: FontWeight.w900,
        fontSize: 14,
        color: Eps.ink,
      ),
    ),
  );

  Future<void> uploadLessonPdf(
    Map<String, dynamic> l,
    String column,
    String folder,
    String done,
  ) async {
    final picked = await NativeFilePicker.pickPdfOrImage();
    if (picked == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) =>
        messenger.showSnackBar(SnackBar(content: Text(text)));
    final bytes =
        NativeFilePicker.webFiles[picked.path] ??
        await File(picked.path).readAsBytes();
    const maxBytes = 10 * 1024 * 1024;
    if (bytes.length > maxBytes) {
      final mb = (bytes.length / (1024 * 1024)).toStringAsFixed(1);
      say(
        'حجم الملف $mb ميغابايت، والحد الأقصى 10 ميغابايت. صغّر الملف ثم أعد المحاولة.',
      );
      return;
    }
    if (!mounted) return;
    // A blocking progress window while the file uploads, so the page never
    // looks stuck; it always closes, on success, error or timeout.
    final nav = Navigator.of(context, rootNavigator: true);
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const PopScope(
          canPop: false,
          child: AlertDialog(
            content: Row(
              children: [
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                SizedBox(width: 16),
                Expanded(child: Text('جارِ رفع الملف...')),
              ],
            ),
          ),
        ),
      ),
    );
    try {
      final url = await repo
          .uploadExamFile(bytes, 'lessons/${l['id']}/$folder')
          .timeout(const Duration(minutes: 3));
      await repo
          .update('lessons', '${l['id']}', {column: url})
          .timeout(const Duration(seconds: 30));
      // Update the row in place instead of reloading the whole dashboard.
      if (mounted) {
        setState(() {
          for (final row in rows('lessons')) {
            if ('${row['id']}' == '${l['id']}') row[column] = url;
          }
        });
      }
      say(done);
    } on TimeoutException {
      say('انتهت مهلة الرفع. تحقق من الإنترنت ثم أعد المحاولة.');
    } on Object catch (e) {
      say('خطأ: ${friendlyApiError(e)}');
    } finally {
      nav.pop();
    }
  }

  Widget lessonRow(Map<String, dynamic> l) => rowTile(
    title: '${l['title']}',
    subtitle: [
      subjectName(l['subject_id']).isEmpty
          ? '${l['subject'] ?? ''}'
          : subjectName(l['subject_id']),
      if ('${l['unit'] ?? ''}'.isNotEmpty) '${l['unit']}',
      if ('${l['duration'] ?? ''}'.isNotEmpty) '${l['duration']}',
    ].join(' • '),
    badges: [
      if (l['is_free'] == true) const EpsBadge('مجاني', tone: EpsTone.green),
      if (l['is_published'] == false)
        const EpsBadge('مسودة', tone: EpsTone.gray),
    ],
    extra: [
      IconButton(
        tooltip: 'مشاهدة الدرس',
        icon: const Icon(Icons.play_circle_outline_rounded, size: 19),
        onPressed: () => pushPage(context, _AdminLessonViewer(lesson: l)),
      ),
      IconButton(
        tooltip: 'ربط ملف بالفيديو',
        icon: const Icon(Icons.attach_file_rounded, size: 19),
        onPressed: () => pushPage(
          context,
          AdminAttachments(
            initialSubjectId: '${l['subject_id'] ?? ''}',
            initialLessonId: '${l['id'] ?? ''}',
          ),
        ),
      ),
      IconButton(
        tooltip: '${l['pdf_url'] ?? ''}'.isEmpty
            ? 'رفع ملخص الدرس (PDF أو صورة)'
            : 'استبدال ملخص الدرس (PDF أو صورة)',
        icon: Icon(
          Icons.picture_as_pdf_rounded,
          size: 19,
          color: '${l['pdf_url'] ?? ''}'.isEmpty ? null : Eps.green,
        ),
        onPressed: () =>
            uploadLessonPdf(l, 'pdf_url', 'resume', 'تم رفع الملخص'),
      ),
      IconButton(
        tooltip: '${l['exercises_url'] ?? ''}'.isEmpty
            ? 'رفع التمارين المحلولة (PDF أو صورة)'
            : 'استبدال التمارين المحلولة (PDF أو صورة)',
        icon: Icon(
          Icons.assignment_turned_in_rounded,
          size: 19,
          color: '${l['exercises_url'] ?? ''}'.isEmpty ? null : Eps.green,
        ),
        onPressed: () =>
            uploadLessonPdf(l, 'exercises_url', 'exercises', 'تم رفع التمارين'),
      ),
    ],
    onEdit: () async {
      final values = await _editDialog(
        context,
        title: 'تعديل الدرس',
        fields: lessonFields,
        initial: l,
      );
      if (values != null) {
        await run(
          () => repo.update('lessons', '${l['id']}', {
            for (final f in lessonFields) f.key: values[f.key],
            ...lessonDefaults(values),
          }),
          'تم الحفظ',
        );
      }
    },
    onDelete: () => confirmDelete('lessons', l['id']),
  );

  List<_Field> get liveFields => [
    const _Field('title', 'عنوان الجلسة', required: true),
    _Field(
      'subject_id',
      'المادة',
      kind: _FieldKind.choice,
      options: subjectOptions,
      required: true,
    ),
    _Field(
      'teacher_id',
      'الأستاذ',
      kind: _FieldKind.choice,
      options: teacherOptions,
    ),
    const _Field(
      'starts_at',
      'موعد البدء',
      kind: _FieldKind.dateTime,
      required: true,
    ),
    const _Field('duration_minutes', 'المدة بالدقائق', kind: _FieldKind.number),
    const _Field(
      'live_url',
      'رابط خارجي (اختياري، اتركه فارغاً للبث داخل التطبيق)',
    ),
    const _Field(
      'show_link',
      'إظهار رابط البث للطلاب',
      kind: _FieldKind.toggle,
    ),
    const _Field('recording_url', 'رابط التسجيل بعد الجلسة'),
    const _Field('attendees_count', 'عدد المشاهدين', kind: _FieldKind.number),
    const _Field('is_free', 'جلسة مجانية', kind: _FieldKind.toggle),
    const _Field('is_live', 'البث مباشر الآن', kind: _FieldKind.toggle),
  ];

  /// Files shared by students: approve or reject. Approval gives the uploader
  /// assistant tokens (once, by a database trigger).
  List<Widget> studentFilesReview() {
    final users = {for (final u in rows('students')) '${u['id']}': u};
    final files = rows('student_files');
    final pending = files.where((f) => f['status'] == 'pending').toList();
    final decided = files.where((f) => f['status'] != 'pending').toList();
    Widget row(Map<String, dynamic> f) {
      final uploader = users['${f['uploader_id']}'];
      final status = '${f['status']}';
      final specialty = [
        f['faculty'],
        f['track'],
        f['level'],
      ].map((x) => '$x').where((x) => x.isNotEmpty).join(' • ');
      return rowTile(
        title: '${f['title']}',
        subtitle: [
          if (uploader != null) '${uploader['name']}',
          if ('${f['subject_name'] ?? ''}'.isNotEmpty) '${f['subject_name']}',
          if (specialty.isNotEmpty) specialty,
          if (f['file_url'] != null) 'فتح الملف من الرابط',
        ].join(' • '),
        badges: [
          switch (status) {
            'approved' => const EpsBadge('مقبول', tone: EpsTone.green),
            'rejected' => const EpsBadge('مرفوض', tone: EpsTone.red),
            _ => const EpsBadge('قيد المراجعة', tone: EpsTone.orange),
          },
        ],
        extra: [
          if (f['file_url'] != null)
            IconButton(
              tooltip: 'فتح الملف',
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              onPressed: () => launchUrl(
                Uri.parse('${f['file_url']}'),
                mode: LaunchMode.externalApplication,
              ),
            ),
          if (status != 'approved')
            IconButton(
              tooltip: 'قبول',
              icon: const Icon(Icons.check_circle_outline, color: Eps.green),
              onPressed: () => run(
                () => repo.setStudentFileStatus('${f['id']}', 'approved'),
                'تم قبول الملف ومكافأة صاحبه',
              ),
            ),
          if (status != 'rejected')
            IconButton(
              tooltip: 'رفض',
              icon: const Icon(Icons.cancel_outlined, color: Eps.red),
              onPressed: () => run(
                () => repo.setStudentFileStatus('${f['id']}', 'rejected'),
                'تم رفض الملف',
              ),
            ),
        ],
      );
    }

    final faculties = rows('faculties');
    final pendingFaculties = faculties.where((f) => f['status'] == 'pending');
    Future<void> setFaculty(
      Map<String, dynamic> f,
      String status,
      String done,
    ) => run(
      () => repo.client
          .from('faculties')
          .update({'status': status})
          .eq('id', '${f['id']}'),
      done,
    );
    return [
      if (pendingFaculties.isNotEmpty) ...[
        const Text(
          'كليات يقترحها الطلاب',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        for (final f in pendingFaculties)
          rowTile(
            title: '${f['name']}',
            subtitle: 'عند الموافقة تُضاف للقائمة لجميع الطلاب',
            badges: const [EpsBadge('قيد المراجعة', tone: EpsTone.orange)],
            extra: [
              IconButton(
                tooltip: 'موافقة',
                icon: const Icon(Icons.check_circle_outline, color: Eps.green),
                onPressed: () =>
                    setFaculty(f, 'approved', 'تمت إضافة الكلية للقائمة'),
              ),
              IconButton(
                tooltip: 'رفض',
                icon: const Icon(Icons.cancel_outlined, color: Eps.red),
                onPressed: () => setFaculty(f, 'rejected', 'تم رفض الكلية'),
              ),
            ],
          ),
        const SizedBox(height: 12),
      ],
      FlatCard(
        shadow: false,
        radius: 14,
        color: Eps.blueSoft,
        border: Colors.transparent,
        child: const Text(
          'راجع الملفات قبل نشرها: تأكد أنها مفيدة، وأنها لا تنتهك حقوق الأساتذة. عند القبول سيتم زيادة رصيد المساعد لدى صاحبها فقط.',
          style: TextStyle(fontSize: 10, color: Eps.ink, height: 1.6),
        ),
      ),
      const SizedBox(height: 10),
      if (pending.isEmpty)
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'لا توجد ملفات بانتظار المراجعة.',
            style: TextStyle(fontSize: 10, color: Eps.muted),
          ),
        ),
      for (final f in pending) row(f),
      if (decided.isNotEmpty) ...[
        const SizedBox(height: 10),
        const Text(
          'تمت مراجعتها',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        for (final f in decided) row(f),
      ],
    ];
  }

  /// Plans offered to students. Price = the subjects' price, paid once; the
  /// months set how long the subscription lasts.
  List<Widget> plans() {
    const fields = [
      _Field('title', 'اسم الخطة', required: true),
      _Field('subtitle', 'وصف قصير (مثال: سنة دراسية كاملة)'),
      _Field('badge', 'شارة (مثال: سنوي)'),
      _Field('months', 'مدة الاشتراك بالأشهر', kind: _FieldKind.number),
      _Field('discount_percent', 'تخفيض %', kind: _FieldKind.number),
      _Field('active', 'معروضة للطلاب', kind: _FieldKind.toggle),
    ];
    Future<void> save(Map<String, dynamic>? row) async {
      final values = await _editDialog(
        context,
        title: row == null ? 'خطة جديدة' : 'تعديل الخطة',
        fields: fields,
        initial: row ?? {'months': 12, 'discount_percent': 0, 'active': true},
      );
      if (values == null) {
        return;
      }
      final payload = {for (final f in fields) f.key: values[f.key]};
      await run(() async {
        final table = repo.client.from('plans');
        if (row == null) {
          await table.insert({
            ...payload,
            'code': 'plan-${DateTime.now().millisecondsSinceEpoch}',
            'sort_order': rows('plans').length + 1,
          });
        } else {
          await table.update(payload).eq('code', '${row['code']}');
        }
      }, 'تم حفظ الخطة');
    }

    final paid = rows('plans').where((p) => p['is_free'] != true).toList();
    final hasActiveColumn = paid.any((p) => p.containsKey('active'));
    return [
      FlatCard(
        shadow: false,
        radius: 14,
        color: Eps.blueSoft,
        border: Colors.transparent,
        child: const Text(
          'سعر أي خطة = سعر المواد التي يختارها الطالب، يدفعه مرة واحدة. مدة الخطة بالأشهر تحدد متى ينتهي الاشتراك. إذا كانت هناك خطة واحدة معروضة ينتقل الطالب مباشرة إلى الدفع.',
          style: TextStyle(fontSize: 10, color: Eps.ink, height: 1.6),
        ),
      ),
      const SizedBox(height: 10),
      if (!hasActiveColumn)
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'لتفعيل إظهار/إخفاء الخطط شغّل كود SQL الخاص بالخطط مرة واحدة في Supabase.',
            style: TextStyle(fontSize: 10, color: Eps.red),
          ),
        ),
      addButton('خطة جديدة', () => save(null)),
      for (final p in paid)
        rowTile(
          title: '${p['title']}',
          subtitle: [
            '${p['months'] ?? 0} شهر',
            if (((p['discount_percent'] as num?) ?? 0) > 0)
              'تخفيض ${p['discount_percent']}%',
            if ('${p['subtitle'] ?? ''}'.isNotEmpty) '${p['subtitle']}',
          ].join(' • '),
          badges: [
            if (p['active'] == false)
              const EpsBadge('مخفية', tone: EpsTone.gray)
            else
              const EpsBadge('معروضة', tone: EpsTone.green),
          ],
          extra: [
            if (hasActiveColumn)
              Switch(
                value: p['active'] != false,
                onChanged: (v) => run(
                  () => repo.client
                      .from('plans')
                      .update({'active': v})
                      .eq('code', '${p['code']}'),
                  v ? 'الخطة معروضة للطلاب' : 'تم إخفاء الخطة',
                ),
              ),
          ],
          onEdit: () => save(p),
        ),
    ];
  }

  List<Widget> live() => [
    Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: EpsPrimaryButton(
        label: 'استوديو البث المباشر',
        icon: Icons.sensors_rounded,
        color: Eps.red,
        onPressed: () => pushPage(context, const LiveHostPage()),
      ),
    ),
    addButton(
      'جدولة جلسة',
      () => edit(
        'live_sessions',
        'جلسة جديدة',
        liveFields,
        defaults: {'duration_minutes': 60},
      ),
    ),
    for (final s in rows('live'))
      Builder(
        builder: (context) {
          final session = EpsLiveSession.fromRow(s);
          return rowTile(
            title: session.title,
            subtitle:
                '${subjectName(s['subject_id'])} • ${liveWhen(session.startsAt)} • ${session.durationMinutes} دقيقة',
            badges: [
              switch (session.state) {
                LiveState.live => const EpsBadge('مباشر', tone: EpsTone.red),
                LiveState.upcoming => const EpsBadge('قادمة'),
                LiveState.past => const EpsBadge('انتهت', tone: EpsTone.gray),
              },
              if (session.isFree) const EpsBadge('مجانية', tone: EpsTone.green),
            ],
            onEdit: () =>
                edit('live_sessions', 'تعديل الجلسة', liveFields, row: s),
            onDelete: () => confirmDelete('live_sessions', s['id']),
          );
        },
      ),
  ];

  Future<void> moveReceipts() async {
    final progress = ValueNotifier<int>(0);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        content: ValueListenableBuilder<int>(
          valueListenable: progress,
          builder: (_, n, _) => Row(
            children: [
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              const SizedBox(width: 16),
              Expanded(child: Text('جارٍ نقل الوصولات… تم نقل $n')),
            ],
          ),
        ),
      ),
    );
    String message;
    try {
      final moved = await repo.moveInlineReceipts(
        onProgress: (n) => progress.value = n,
      );
      message = moved == 0
          ? 'لا توجد وصولات مخزّنة داخل قاعدة البيانات'
          : 'تم نقل $moved وصل إلى التخزين';
    } on Object catch (e) {
      message = 'توقف النقل بعد ${progress.value} وصل: ${friendlyApiError(e)}';
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> showReceipt(String subscriptionId) async {
    final String url;
    try {
      final row = await repo.client
          .from('subject_subscriptions')
          .select('receipt_url')
          .eq('id', subscriptionId)
          .single();
      url = '${row['receipt_url'] ?? ''}';
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تحميل الوصل: ${friendlyApiError(e)}')),
        );
      }
      return;
    }
    if (!mounted) return;
    if (url.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('لا يوجد وصل لهذا الطلب')));
      return;
    }
    final bytes = imageBytesFromDataUri(url);
    await showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        child: InteractiveViewer(
          child: bytes != null ? Image.memory(bytes) : Image.network(url),
        ),
      ),
    );
  }

  List<Widget> payments() {
    final students = {for (final u in rows('students')) '${u['id']}': u};
    // Only the requests waiting for review (قيد المراجعة). Subjects sent with
    // the same receipt are one payment, reviewed together.
    final batches = <String, List<EpsSubscription>>{};
    for (final s in rows('subs').where((s) => s['status'] == 'pending')) {
      final sub = EpsSubscription.fromRow(s);
      // Older requests have one number per subject but share the send time.
      final key = sub.ref.startsWith('EPS-') || sub.ref.isEmpty
          ? '${sub.studentId}|${sub.createdAt.toIso8601String().substring(0, 19)}'
          : '${sub.studentId}|${sub.ref}';
      (batches[key] ??= []).add(sub);
    }
    return [
      if (!isMarketer)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            icon: const Icon(Icons.cloud_upload_outlined, size: 18),
            label: const Text('نقل صور الوصولات القديمة إلى التخزين'),
            onPressed: moveReceipts,
          ),
        ),
      for (final batch in batches.values)
        Builder(
          builder: (context) {
            final sub = batch.first;
            final student = students[sub.studentId];
            final badge = subscriptionBadge(sub)!;
            final total = batch.fold<int>(0, (t, s) => t + s.amount);
            return rowTile(
              title:
                  '${student?['name'] ?? 'طالب'} — ${batch.map((s) => subjectName(s.subjectId)).join('، ')}',
              subtitle: [
                {for (final s in batch) s.ref}.join('، '),
                if (batch.length > 1) '${batch.length} مواد',
                'MRU ${formatMru(total)}',
                '${student?['phone'] ?? ''}',
                if (sub.transactionRef.isNotEmpty)
                  'عملية ${sub.transactionRef}',
                if (sub.rejectionReason.isNotEmpty) sub.rejectionReason,
              ].join(' • '),
              badges: [EpsBadge(badge.$1, tone: badge.$2)],
              extra: [
                IconButton(
                  tooltip: 'عرض الوصل',
                  icon: const Icon(Icons.image_outlined, size: 19),
                  onPressed: () => showReceipt(sub.id),
                ),
                IconButton(
                  tooltip: batch.length > 1 ? 'قبول الكل' : 'قبول',
                  icon: const Icon(
                    Icons.check_circle_outline_rounded,
                    color: Eps.green,
                  ),
                  onPressed: () {
                    final months =
                        LearnScope.read(
                          context,
                        ).planByCode(sub.planCode)?.months ??
                        1;
                    run(
                      () => repo.reviewSubscriptions(
                        subscriptions: batch,
                        approve: true,
                        months: months,
                      ),
                      'تم تفعيل الاشتراك وإشعار الطالب',
                    );
                  },
                ),
                IconButton(
                  tooltip: batch.length > 1 ? 'رفض الكل' : 'رفض',
                  icon: const Icon(Icons.cancel_outlined, color: Eps.red),
                  onPressed: () async {
                    final values = await _editDialog(
                      context,
                      title: 'سبب الرفض',
                      fields: const [_Field('reason', 'السبب', required: true)],
                      initial: const {'reason': 'صورة الوصل غير واضحة'},
                    );
                    if (values != null) {
                      await run(
                        () => repo.reviewSubscriptions(
                          subscriptions: batch,
                          approve: false,
                          reason: '${values['reason']}',
                        ),
                        'تم رفض الطلب وإشعار الطالب',
                      );
                    }
                  },
                ),
              ],
            );
          },
        ),
      if (batches.isEmpty)
        const Text('لا توجد طلبات دفع بعد', style: TextStyle(color: Eps.muted)),
    ];
  }

  List<Widget> students() {
    final subs = rows('subs');
    return [
      for (final u in rows('students'))
        rowTile(
          leading: CircleAvatar(
            backgroundColor: Eps.blueSoft,
            child: Text(
              firstLetter('${u['name']}'),
              style: const TextStyle(color: Eps.blue),
            ),
          ),
          title: '${u['name']}',
          subtitle: [
            '${u['phone']}',
            if ('${u['level'] ?? ''}'.isNotEmpty) '${u['level']}',
            if ('${u['university'] ?? ''}'.isNotEmpty) '${u['university']}',
            '${u['xp'] ?? 0} XP',
            '${subs.where((s) => s['student_id'] == u['id'] && s['status'] == 'active').length} مواد نشطة',
          ].join(' • '),
          badges: [
            if (u['status'] != 'active')
              EpsBadge('${u['status']}', tone: EpsTone.gray),
          ],
          extra: [
            IconButton(
              tooltip: 'تسجيل خروج الطالب من جلسته',
              icon: const Icon(Icons.logout_rounded, size: 19, color: Eps.red),
              onPressed: () => endStudentSession(
                context,
                '${u['id']}',
                '${u['name'] ?? 'الطالب'}',
              ),
            ),
            IconButton(
              tooltip: 'الملف الشخصي للطالب',
              icon: const Icon(Icons.person_search_rounded, size: 19),
              onPressed: () => pushPage(
                context,
                AdminStudentProfile(
                  student: u,
                  subjects: rows('subjects'),
                  lessons: rows('lessons'),
                  subs: subs,
                ),
              ),
            ),
          ],
        ),
    ];
  }

  List<Widget> quizzes() {
    final fields = [
      const _Field('title', 'عنوان الاختبار', required: true),
      _Field(
        'subject_id',
        'المادة (فارغ للاختبارات العامة)',
        kind: _FieldKind.choice,
        options: subjectOptions,
      ),
      const _Field(
        'kind',
        'النوع',
        kind: _FieldKind.choice,
        options: {
          'daily': 'تحدي اليوم',
          'subject': 'اختبار مادة',
          'quick': 'لعب سريع',
        },
      ),
      const _Field(
        'exam_format',
        'طريقة الاختبار',
        kind: _FieldKind.choice,
        options: {
          'app': 'أسئلة داخل التطبيق',
          'pdf': 'ملف أو صورة يحلّه الطالب ويرفع إجابته',
        },
      ),
      const _Field(
        'pdf_url',
        'ملف الاختبار أو صورته (لطريقة الملف)',
        kind: _FieldKind.file,
      ),
      const _Field('xp_reward', 'نقاط XP', kind: _FieldKind.number),
      const _Field(
        'question_seconds',
        'ثواني لكل سؤال',
        kind: _FieldKind.number,
      ),
      const _Field(
        'time_limit_seconds',
        'المدة الإجمالية بالثواني',
        kind: _FieldKind.number,
      ),
      const _Field('publish_date', 'تاريخ النشر', kind: _FieldKind.dateTime),
      const _Field('is_free', 'متاح مجاناً', kind: _FieldKind.toggle),
      const _Field('active', 'مفعل', kind: _FieldKind.toggle),
    ];
    Map<String, dynamic> fix(Map<String, dynamic> v) => {
      ...v,
      if (v['publish_date'] != null)
        'publish_date': '${v['publish_date']}'.substring(0, 10),
    };
    return [
      addButton('إضافة اختبار', () async {
        final v = await _editDialog(
          context,
          title: 'اختبار جديد',
          fields: fields,
          initial: {
            'kind': 'subject',
            'exam_format': 'app',
            'xp_reward': 50,
            'question_seconds': 30,
            'time_limit_seconds': 300,
            'active': true,
          },
        );
        if (v != null) {
          await run(() => repo.insert('quizzes', fix(v)), 'تمت إضافة الاختبار');
        }
      }),
      for (final q in rows('quizzes'))
        rowTile(
          title: '${q['title']}',
          subtitle: [
            if (q['subject_id'] != null)
              subjectName(q['subject_id'])
            else
              'عام',
            '${(q['quiz_questions'] as List?)?.length ?? 0} أسئلة',
            '${q['xp_reward']} XP',
            '${q['publish_date']}',
          ].join(' • '),
          badges: [
            if (q['kind'] == 'daily')
              const EpsBadge('تحدي اليوم', tone: EpsTone.orange),
            if (q['exam_format'] == 'pdf')
              const EpsBadge('PDF', tone: EpsTone.blue),
            if (q['is_free'] == true)
              const EpsBadge('مجاني', tone: EpsTone.green),
          ],
          extra: [
            if (q['exam_format'] == 'pdf') ...[
              IconButton(
                tooltip: 'رفع الاختبار (PDF أو صورة)',
                icon: const Icon(Icons.upload_file_rounded, size: 19),
                onPressed: () async {
                  final picked = await NativeFilePicker.pickPdfOrImage();
                  if (picked == null) return;
                  await run(() async {
                    final bytes =
                        NativeFilePicker.webFiles[picked.path] ??
                        await File(picked.path).readAsBytes();
                    final url = await repo.uploadExamFile(
                      bytes,
                      'exams/${q['id']}',
                    );
                    await repo.update('quizzes', '${q['id']}', {
                      'pdf_url': url,
                    });
                  }, 'تم رفع ملف الاختبار');
                },
              ),
              IconButton(
                tooltip: 'إجابات الطلاب والتصحيح',
                icon: const Icon(Icons.inbox_rounded, size: 19),
                onPressed: () => pushPage(
                  context,
                  AdminQuizSubmissions(
                    quizId: '${q['id']}',
                    title: '${q['title']}',
                  ),
                ),
              ),
            ],
            IconButton(
              tooltip: 'الأسئلة',
              icon: const Icon(Icons.quiz_outlined, size: 19),
              onPressed: () => pushPage(context, _QuestionsAdmin(quiz: q)),
            ),
          ],
          onEdit: () async {
            final v = await _editDialog(
              context,
              title: 'تعديل الاختبار',
              fields: fields,
              initial: q,
            );
            if (v != null) {
              await run(
                () => repo.update(
                  'quizzes',
                  '${q['id']}',
                  fix({for (final f in fields) f.key: v[f.key]}),
                ),
                'تم الحفظ',
              );
            }
          },
          onDelete: () => confirmDelete('quizzes', q['id']),
        ),
    ];
  }

  List<Widget> pdfs() {
    final fields = [
      const _Field('title', 'العنوان', required: true),
      _Field(
        'subject_id',
        'المادة',
        kind: _FieldKind.choice,
        options: subjectOptions,
        required: true,
      ),
      const _Field('url', 'الملف', kind: _FieldKind.file, required: true),
      const _Field('page_count', 'عدد الصفحات', kind: _FieldKind.number),
      const _Field('size_text', 'الحجم (2.4 MB)'),
      const _Field('is_free', 'مجاني', kind: _FieldKind.toggle),
    ];
    return [
      addButton('إضافة ملف', () => edit('pdf_resources', 'ملف جديد', fields)),
      for (final p in rows('pdfs'))
        rowTile(
          title: '${p['title']}',
          subtitle: '${subjectName(p['subject_id'])} • ${p['page_count']} صفحة',
          badges: [
            if (p['is_free'] == true)
              const EpsBadge('مجاني', tone: EpsTone.green),
          ],
          onEdit: () => edit('pdf_resources', 'تعديل الملف', fields, row: p),
          onDelete: () => confirmDelete('pdf_resources', p['id']),
        ),
    ];
  }

  List<Widget> announcements() {
    const fields = [
      _Field('title', 'العنوان', required: true),
      _Field('body', 'النص', kind: _FieldKind.multiline),
      _Field('active', 'ظاهر للطلاب', kind: _FieldKind.toggle),
    ];
    return [
      rowTile(
        leading: const Icon(Icons.fact_check_outlined, color: Eps.green),
        title: 'روابط نتائج الكليات',
        subtitle: parseResultsLinks(
          universityResultsUrl,
        ).map((l) => l.name).join(' • '),
        onEdit: () async {
          final v = await _editDialog(
            context,
            title: 'روابط نتائج الكليات',
            fields: const [
              _Field(
                'url',
                'سطر لكل كلية: اسم الكلية | الرابط',
                kind: _FieldKind.multiline,
                required: true,
              ),
            ],
            initial: {'url': universityResultsUrl},
          );
          if (v != null) {
            await run(
              () => repo.saveSetting(
                'universityResultsUrl',
                '${v['url']}'.trim(),
              ),
              'تم حفظ الرابط',
            );
          }
        },
      ),
      const SizedBox(height: 6),
      addButton(
        'إعلان جديد',
        () => edit(
          'announcements',
          'إعلان جديد',
          fields,
          defaults: {'active': true},
        ),
      ),
      for (final a in rows('announcements'))
        rowTile(
          title: '${a['title']}',
          subtitle: '${a['body']}',
          badges: [
            if (a['active'] == false)
              const EpsBadge('مخفي', tone: EpsTone.gray),
          ],
          onEdit: () => edit('announcements', 'تعديل الإعلان', fields, row: a),
          onDelete: () => confirmDelete('announcements', a['id']),
        ),
    ];
  }
}

class _Sidebar extends StatefulWidget {
  const _Sidebar({
    required this.index,
    required this.pending,
    required this.onSelect,
    this.marketer = false,
  });

  final int index;
  final int pending;
  final ValueChanged<int> onSelect;

  /// A marketer sees only the payment pages.
  final bool marketer;

  /// The menu groups: a title, an icon and the section indexes inside.
  static const groups = <(String, IconData, List<String>)>[
    ('الرئيسية', Icons.home_rounded, ['نظرة عامة']),
    (
      'الدفع والاشتراكات',
      Icons.payments_rounded,
      [
        'طلبات الدفع',
        'المشتركون',
        'المواد والمشتركون',
        'التقارير المالية',
        'كل الأسعار',
        'طرق الدفع',
        'المصاريف',
      ],
    ),
    (
      'الطلاب',
      Icons.school_rounded,
      [
        'حسابات الطلاب',
        'تسجيل الطلاب',
        'الطلاب الحضوريون',
        'ملفات الطلاب',
        'تقييمات الطلاب',
      ],
    ),
    (
      'المجموعات والتواصل',
      Icons.forum_rounded,
      ['إدارة المجموعات', 'مجموعات الدردشة', 'الإعلانات', 'الرسائل اليومية'],
    ),
    (
      'التعليم والمحتوى',
      Icons.menu_book_rounded,
      [
        'المواد',
        'الأساتذة',
        'الدروس',
        'البث المباشر',
        'الاختبارات',
        'ملفات المواد',
        'الأقسام',
      ],
    ),
    (
      'الإعدادات',
      Icons.settings_rounded,
      ['الذكاء الاصطناعي', 'إعدادات التطبيق', 'صلاحيات الإدارة'],
    ),
  ];

  @override
  State<_Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<_Sidebar> {
  /// Groups the admin opened; the group of the current section is always open.
  final open = <int>{};

  Widget item(int i, {bool nested = true}) => Padding(
    padding: EdgeInsetsDirectional.only(bottom: 4, start: nested ? 14 : 0),
    child: Material(
      color: i == widget.index ? Eps.blue : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => widget.onSelect(i),
        child: SizedBox(
          height: 40,
          child: Row(
            children: [
              const SizedBox(width: 12),
              Icon(
                _AdminConsoleState.sections[i].$2,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _AdminConsoleState.sections[i].$1,
                  style: const TextStyle(fontSize: 11, color: Colors.white),
                ),
              ),
              if (i == _AdminConsoleState.indexOf('طلبات الدفع') &&
                  widget.pending > 0)
                badge(widget.pending),
            ],
          ),
        ),
      ),
    ),
  );

  Widget badge(int n) => Container(
    margin: const EdgeInsets.only(left: 10),
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: Eps.red,
      borderRadius: BorderRadius.circular(9),
    ),
    child: Text('$n', style: const TextStyle(fontSize: 9, color: Colors.white)),
  );

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var g = 0; g < _Sidebar.groups.length; g++) {
      final (title, icon, labels) = _Sidebar.groups[g];
      final items = [
        for (final l in labels)
          if ((l != 'صلاحيات الإدارة' ||
                  StoreScope.of(context).currentAdminIsDeveloper) &&
              (!widget.marketer ||
                  _AdminConsoleState.marketerSections.contains(l)))
            _AdminConsoleState.indexOf(l),
      ];
      if (items.isEmpty) continue;
      if (items.length == 1) {
        children.add(item(items.first, nested: false));
        continue;
      }
      final isOpen = open.contains(g) || items.contains(widget.index);
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 4),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() {
              if (!open.remove(g)) open.add(g);
            }),
            child: SizedBox(
              height: 40,
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  Icon(icon, color: const Color(0xFFB4C0E0), size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFB4C0E0),
                      ),
                    ),
                  ),
                  if (!isOpen &&
                      labels.contains('طلبات الدفع') &&
                      widget.pending > 0)
                    badge(widget.pending),
                  Icon(
                    isOpen
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: const Color(0xFFB4C0E0),
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                ],
              ),
            ),
          ),
        ),
      );
      if (isOpen) {
        for (final i in items) {
          children.add(item(i));
        }
      }
    }
    return Container(
      color: _adminNavy,
      padding: const EdgeInsets.fromLTRB(14, 22, 14, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              EpsLogo(size: 44, shadow: null),
              SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'أبسيلون',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    'لوحة التحكم',
                    style: TextStyle(fontSize: 8, color: Color(0xFFB4C0E0)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 22),
          Expanded(child: ListView(children: children)),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              side: const BorderSide(color: Color(0x40FFFFFF)),
              minimumSize: const Size.fromHeight(40),
            ),
            onPressed: () => StoreScope.of(context).logout(),
            icon: const Icon(Icons.logout_rounded, size: 17),
            label: const Text('تسجيل الخروج', style: TextStyle(fontSize: 10)),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard(this.icon, this.label, this.value, this.note);

  final IconData icon;
  final String label;
  final String value;
  final String note;

  @override
  Widget build(BuildContext context) {
    return FlatCard(
      radius: 20,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(fontSize: 8, color: Eps.muted),
                    ),
                    const SizedBox(height: 10),
                    FittedBox(
                      child: Text(
                        value,
                        style: const TextStyle(
                          fontFamily: Eps.fontNum,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Eps.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Eps.blueSoft,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: Eps.blue),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(note, style: const TextStyle(fontSize: 7, color: Eps.green)),
        ],
      ),
    );
  }
}

/// Exercises of one lesson.
class _ExercisesAdmin extends StatefulWidget {
  const _ExercisesAdmin({required this.lesson});

  final Map<String, dynamic> lesson;

  @override
  State<_ExercisesAdmin> createState() => _ExercisesAdminState();
}

class _ExercisesAdminState extends State<_ExercisesAdmin> {
  List<Map<String, dynamic>> items = [];

  LearnRepository get repo => LearnScope.read(context).repo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  Future<void> load() async {
    final rows = await repo.client
        .from('lesson_exercises')
        .select()
        .eq('lesson_id', '${widget.lesson['id']}')
        .order('sort_order');
    setState(
      () => items = (rows as List)
          .whereType<Map>()
          .map(Map<String, dynamic>.from)
          .toList(),
    );
  }

  Future<void> edit([Map<String, dynamic>? row]) async {
    const fields = [
      _Field(
        'question',
        'نص التمرين',
        kind: _FieldKind.multiline,
        required: true,
      ),
      _Field('illustration', 'المعطيات / المعادلة'),
      _Field(
        'steps',
        'خطوات الحل (كل خطوة في سطر)',
        kind: _FieldKind.multiline,
      ),
      _Field('sort_order', 'الترتيب', kind: _FieldKind.number),
      _Field('is_free', 'مجاني', kind: _FieldKind.toggle),
    ];
    final v = await _editDialog(
      context,
      title: row == null ? 'تمرين جديد' : 'تعديل التمرين',
      fields: fields,
      initial: row == null
          ? const {}
          : {
              ...row,
              'steps': ((row['solution_steps'] as List?) ?? []).join('\n'),
            },
    );
    if (v == null) {
      return;
    }
    final payload = {
      'lesson_id': widget.lesson['id'],
      'question': v['question'],
      'illustration': v['illustration'],
      'sort_order': v['sort_order'],
      'is_free': v['is_free'] == true,
      'solution_steps': '${v['steps'] ?? ''}'
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(),
    };
    row == null
        ? await repo.insert('lesson_exercises', payload)
        : await repo.update('lesson_exercises', '${row['id']}', payload);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    return EpsPage(
      title: 'تمارين: ${widget.lesson['title']}',
      bottom: EpsPrimaryButton(
        label: 'إضافة تمرين',
        icon: Icons.add_rounded,
        onPressed: edit,
      ),
      children: [
        for (final e in items)
          ListTile(
            title: Text('${e['question']}'),
            subtitle: Text(
              '${(e['solution_steps'] as List?)?.length ?? 0} خطوات',
            ),
            onTap: () => edit(e),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline_rounded, color: Eps.red),
              onPressed: () async {
                await repo.delete('lesson_exercises', '${e['id']}');
                await load();
              },
            ),
          ),
      ],
    );
  }
}

/// Questions of one quiz.
class _QuestionsAdmin extends StatefulWidget {
  const _QuestionsAdmin({required this.quiz});

  final Map<String, dynamic> quiz;

  @override
  State<_QuestionsAdmin> createState() => _QuestionsAdminState();
}

class _QuestionsAdminState extends State<_QuestionsAdmin> {
  List<Map<String, dynamic>> items = [];

  LearnRepository get repo => LearnScope.read(context).repo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  Future<void> load() async {
    final rows = await repo.client
        .from('quiz_questions')
        .select()
        .eq('quiz_id', '${widget.quiz['id']}')
        .order('sort_order');
    setState(
      () => items = (rows as List)
          .whereType<Map>()
          .map(Map<String, dynamic>.from)
          .toList(),
    );
  }

  Future<void> edit([Map<String, dynamic>? row]) async {
    const fields = [
      _Field('prompt', 'السؤال', required: true),
      _Field('formula', 'المعادلة (اختياري)'),
      _Field('a', 'الخيار A', required: true),
      _Field('b', 'الخيار B', required: true),
      _Field('c', 'الخيار C'),
      _Field('d', 'الخيار D'),
      _Field(
        'correct',
        'الإجابة الصحيحة',
        kind: _FieldKind.choice,
        options: {'0': 'A', '1': 'B', '2': 'C', '3': 'D'},
        required: true,
      ),
      _Field('explanation', 'شرح الإجابة', kind: _FieldKind.multiline),
      _Field('sort_order', 'الترتيب', kind: _FieldKind.number),
    ];
    final opts = (row?['options'] as List?) ?? const [];
    final v = await _editDialog(
      context,
      title: row == null ? 'سؤال جديد' : 'تعديل السؤال',
      fields: fields,
      initial: row == null
          ? {'correct': '0', 'sort_order': items.length}
          : {
              ...row,
              'a': opts.isNotEmpty ? opts[0] : '',
              'b': opts.length > 1 ? opts[1] : '',
              'c': opts.length > 2 ? opts[2] : '',
              'd': opts.length > 3 ? opts[3] : '',
              'correct': '${row['correct_index']}',
            },
    );
    if (v == null) {
      return;
    }
    final options = [
      for (final k in ['a', 'b', 'c', 'd'])
        if ('${v[k] ?? ''}'.isNotEmpty) '${v[k]}',
    ];
    final payload = {
      'quiz_id': widget.quiz['id'],
      'prompt': v['prompt'],
      'formula': v['formula'] ?? '',
      'options': options,
      'correct_index': int.tryParse('${v['correct']}') ?? 0,
      'explanation': v['explanation'] ?? '',
      'sort_order': v['sort_order'] ?? 0,
    };
    row == null
        ? await repo.insert('quiz_questions', payload)
        : await repo.update('quiz_questions', '${row['id']}', payload);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    return EpsPage(
      title: 'أسئلة: ${widget.quiz['title']}',
      bottom: EpsPrimaryButton(
        label: 'إضافة سؤال',
        icon: Icons.add_rounded,
        onPressed: edit,
      ),
      children: [
        for (final q in items)
          ListTile(
            title: Text('${q['prompt']}'),
            subtitle: Text(((q['options'] as List?) ?? []).join(' • ')),
            onTap: () => edit(q),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline_rounded, color: Eps.red),
              onPressed: () async {
                await repo.delete('quiz_questions', '${q['id']}');
                await load();
              },
            ),
          ),
      ],
    );
  }
}

/// A full admin screen opened from the console's list (it cannot be embedded).
/// The admin previews a lesson video as students see it (no subscription check).
class _AdminLessonViewer extends StatelessWidget {
  const _AdminLessonViewer({required this.lesson});

  final Map<String, dynamic> lesson;

  @override
  Widget build(BuildContext context) {
    final url = '${lesson['url'] ?? ''}'.trim();
    return Scaffold(
      backgroundColor: Eps.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
          child: Column(
            children: [
              EpsPageHeader(title: '${lesson['title'] ?? 'درس'}'),
              Expanded(
                child: url.isEmpty
                    ? const EmptyState(text: 'لا يوجد رابط فيديو لهذا الدرس.')
                    : Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: SecureContentViewerPage(
                            title: '${lesson['title'] ?? ''}',
                            url: url,
                            kind: SecureContentKind.video,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Each student's status (subscription) and assistant balance left today and
/// this month. The balances are fetched on demand, one student at a time.
class AdminStudentBalances extends StatefulWidget {
  const AdminStudentBalances({
    required this.students,
    required this.subs,
    this.embedded = false,
    super.key,
  });

  final List<Map<String, dynamic>> students;
  final List<Map<String, dynamic>> subs;

  /// Shown inside the admin page (a tab), without its own page header.
  final bool embedded;

  @override
  State<AdminStudentBalances> createState() => _AdminStudentBalancesState();
}

class _AdminStudentBalancesState extends State<AdminStudentBalances> {
  String query = '';
  final balances = <String, ({int dailyLeftPct, int monthlyLeftPct})?>{};
  bool checking = false;
  int done = 0;

  List<EpsSubscription> subsOf(String studentId) => [
    for (final s in widget.subs)
      if (EpsSubscription.fromRow(s).studentId == studentId)
        EpsSubscription.fromRow(s),
  ];

  String statusOf(String studentId) {
    final subs = subsOf(studentId);
    final active = subs
        .where((s) => s.status == SubscriptionStatus.active)
        .length;
    if (active > 0) return 'مشترك ($active مادة)';
    if (subs.any((s) => s.status == SubscriptionStatus.pending)) {
      return 'طلب قيد المراجعة';
    }
    return 'الخطة المجانية';
  }

  Future<void> checkBalances() async {
    final repo = LearnScope.read(context).repo;
    setState(() {
      checking = true;
      done = 0;
    });
    for (final u in widget.students) {
      final id = '${u['id']}';
      final b = await repo.assistantBalance(id);
      if (!mounted) return;
      setState(() {
        balances[id] = b;
        done++;
      });
    }
    if (mounted) setState(() => checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final q = query.trim().toLowerCase();
    final students = [
      for (final u in widget.students)
        if (q.isEmpty ||
            '${u['name'] ?? ''} ${u['phone'] ?? ''}'.toLowerCase().contains(q))
          u,
    ]..sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));
    final children = <Widget>[
      TextField(
        decoration: const InputDecoration(
          prefixIcon: Icon(Icons.search_rounded),
          hintText: 'ابحث بالاسم أو الهاتف',
        ),
        onChanged: (v) => setState(() => query = v),
      ),
      const SizedBox(height: 12),
      EpsPrimaryButton(
        label: checking
            ? 'جارٍ التحديث ($done/${widget.students.length})'
            : 'تحديث الأرصدة',
        icon: Icons.refresh_rounded,
        loading: checking,
        onPressed: checking ? () {} : checkBalances,
      ),
      const SizedBox(height: 12),
      if (students.isEmpty)
        const Text(
          'لا يوجد طلاب بعد.',
          style: TextStyle(fontSize: 10, color: Eps.muted),
        ),
      for (final u in students)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: FlatCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${u['name'] ?? 'طالب'} • ${u['phone'] ?? ''}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  statusOf('${u['id']}'),
                  style: const TextStyle(fontSize: 10, color: Eps.muted),
                ),
                Text(
                  _balanceText('${u['id']}'),
                  style: const TextStyle(fontSize: 10, color: Eps.muted),
                ),
              ],
            ),
          ),
        ),
    ];
    if (widget.embedded) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
        children: children,
      );
    }
    return EpsPage(title: 'أرصدة الطلاب والاشتراكات', children: children);
  }

  String _balanceText(String id) {
    if (!balances.containsKey(id)) return 'الرصيد: لم يُحدَّث بعد';
    final b = balances[id];
    if (b == null) return 'الرصيد: غير معروف';
    return 'الرصيد: يومي ${b.dailyLeftPct}% • شهري ${b.monthlyLeftPct}%';
  }
}
