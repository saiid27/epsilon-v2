part of '../main.dart';

/// The build number of this app: keep it equal to the number after `+` in
/// pubspec.yaml's version. When the admin sets `min_app_release` in
/// app_settings above this number, the app shows only an "update now" screen.
const int kAppRelease = 318;

/// Blocks an outdated app until the student installs the new version.
/// The web version is always the latest, so it is never blocked.
class ForceUpdateGate extends StatefulWidget {
  const ForceUpdateGate({required this.child, super.key});

  final Widget child;

  @override
  State<ForceUpdateGate> createState() => _ForceUpdateGateState();
}

class _ForceUpdateGateState extends State<ForceUpdateGate> {
  static const _androidStore =
      'https://play.google.com/store/apps/details?id=com.epsilon.academy.said';

  bool outdated = false;
  String storeUrl = '';
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onResume: () => unawaited(check()));
    unawaited(check());
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  Future<void> check() async {
    if (kIsWeb) return;
    try {
      final rows = await Supabase.instance.client
          .from('app_settings')
          .select('key,value')
          .inFilter('key', [
            'min_app_release',
            'android_store_url',
            'ios_store_url',
          ]);
      final s = {
        for (final r in (rows as List).whereType<Map>())
          '${r['key']}': '${r['value'] ?? ''}'.trim(),
      };
      final min = int.tryParse(s['min_app_release'] ?? '') ?? 0;
      final url = Platform.isIOS
          ? (s['ios_store_url'] ?? '')
          : ((s['android_store_url'] ?? '').isEmpty
                ? _androidStore
                : s['android_store_url']!);
      if (mounted) {
        setState(() {
          outdated = kAppRelease < min;
          storeUrl = url;
        });
      }
    } on Object {
      // No connection: never block the student on a failed check.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!outdated) return widget.child;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: Eps.bg,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.system_update_rounded,
                    size: 72,
                    color: Eps.blue,
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'يوجد تحديث جديد للتطبيق',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Eps.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'هذا الإصدار قديم. حدّث التطبيق لتتمكن من متابعة دروسك.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Eps.muted),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: storeUrl.isEmpty
                          ? null
                          : () => launchUrl(
                              Uri.parse(storeUrl),
                              mode: LaunchMode.externalApplication,
                            ),
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('تحديث الآن'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
