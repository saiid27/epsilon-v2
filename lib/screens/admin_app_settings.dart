part of '../main.dart';

/// The admin edits app links, contact numbers and texts here, so a change
/// does not need a new app release.
class AdminAppSettings extends StatefulWidget {
  const AdminAppSettings({super.key});

  @override
  State<AdminAppSettings> createState() => _AdminAppSettingsState();
}

class _AdminAppSettingsState extends State<AdminAppSettings> {
  /// Settings the app already reads, with a label and a hint.
  static const known = <(String, String, String)>[
    (
      'support_whatsapp',
      'رقم واتساب الدعم',
      'بالأرقام مع رمز الدولة، مثال 22249677414',
    ),
    ('privacy_policy_url', 'رابط سياسة الخصوصية', 'https://...'),
    ('delete_account_url', 'رابط حذف الحساب', 'https://...'),
    ('universityResultsUrl', 'رابط نتائج الجامعة', 'https://...'),
  ];

  /// Internal keys the app writes itself; they are not shown here.
  static const internal = {'anthropicBalanceUsd', 'anthropicBalanceSetAt'};

  final controllers = <String, TextEditingController>{};
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final learn = LearnScope.read(context);
    for (final (key, _, _) in known) {
      controllers[key] = TextEditingController(
        text: learn.appSettings[key] ?? '',
      );
    }
  }

  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> saveAll() async {
    final learn = LearnScope.read(context);
    setState(() => busy = true);
    try {
      for (final entry in controllers.entries) {
        await learn.repo.saveSetting(entry.key, entry.value.text.trim());
      }
      learn.appSettings = await learn.repo.allSettings();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تم حفظ الإعدادات')));
      }
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyApiError(e))));
      }
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> addCustom() async {
    final learn = LearnScope.read(context);
    final key = TextEditingController();
    final value = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('إعداد جديد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: key,
              decoration: const InputDecoration(
                labelText: 'المفتاح (بالإنجليزية، بدون مسافات)',
              ),
            ),
            TextField(
              controller: value,
              decoration: const InputDecoration(labelText: 'القيمة'),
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
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (ok != true || key.text.trim().isEmpty) return;
    setState(() => busy = true);
    try {
      await learn.repo.saveSetting(key.text.trim(), value.text.trim());
      learn.appSettings = await learn.repo.allSettings();
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyApiError(e))));
      }
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final learn = LearnScope.of(context);
    final custom = [
      for (final key in learn.appSettings.keys)
        if (!controllers.containsKey(key) && !internal.contains(key)) key,
    ];

    return EpsPage(
      title: 'إعدادات التطبيق',
      action: EpsIconButton(
        icon: Icons.add_rounded,
        tooltip: 'إعداد جديد',
        onTap: busy ? null : addCustom,
      ),
      children: [
        const Text(
          'غيّر الروابط وأرقام التواصل من هنا، ولن تحتاج إلى تحديث التطبيق. اترك الحقل فارغاً لاستخدام القيمة الافتراضية.',
          style: TextStyle(fontSize: 10, color: Eps.muted),
        ),
        const SizedBox(height: 12),
        for (final (key, label, hint) in known)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextField(
              controller: controllers[key],
              decoration: InputDecoration(labelText: label, hintText: hint),
            ),
          ),
        const SizedBox(height: 4),
        FilledButton.icon(
          onPressed: busy ? null : saveAll,
          icon: const Icon(Icons.save_rounded),
          label: Text(busy ? 'جاري الحفظ...' : 'حفظ الإعدادات'),
        ),
        if (custom.isNotEmpty) ...[
          const SizedBox(height: 20),
          const Text(
            'إعدادات إضافية',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          for (final key in custom)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(Eps.radius),
                boxShadow: Eps.cardShadow,
              ),
              child: Text(
                '$key: ${learn.appSettings[key]}',
                style: const TextStyle(fontSize: 11),
              ),
            ),
        ],
      ],
    );
  }
}
