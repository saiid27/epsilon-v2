part of '../main.dart';

/// Screenshots and screen recordings: the phone tells the app (iPhone:
/// screenshot or recording started; browser: the Print Screen key), the
/// student sees a big warning with their name and phone, and the violation
/// is saved for the admin (table security_violations).
class CaptureGuard {
  CaptureGuard._();

  static const _channel = MethodChannel('epsilon/capture_guard');
  static SchoolStore? _store;
  static bool _showing = false;
  static DateTime? _lastLogged;

  static void attach(SchoolStore store) {
    _store = store;
    if (!kIsWeb) {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'violation') {
          report('${call.arguments ?? 'screenshot'}');
        }
        return null;
      });
    }
    HardwareKeyboard.instance.addHandler(_onKey);
    store.addListener(_syncIdentity);
    _syncIdentity();
  }

  static String _lastIdentity = '';

  /// The iPhone screen shown during a recording carries the name too.
  static void _syncIdentity() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    final u = _store?.currentUser;
    final name = u?.name.trim() ?? '';
    final phone = u?.phone.trim() ?? '';
    final key = '$name|$phone';
    if (key == _lastIdentity) return;
    _lastIdentity = key;
    unawaited(
      _channel
          .invokeMethod<void>('setIdentity', {'name': name, 'phone': phone})
          .catchError((Object _) {}),
    );
  }

  static bool _onKey(KeyEvent event) {
    if (event.logicalKey == LogicalKeyboardKey.printScreen) {
      report('screenshot');
    }
    return false;
  }

  static String get _platform {
    final os = switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      _ => 'desktop',
    };
    return kIsWeb ? 'web-$os' : os;
  }

  static void report(String kind) {
    final user = _store?.currentUser;
    // Only students are warned; the admin and teachers may take screenshots.
    if (user == null || user.role != UserRole.student) return;
    final now = DateTime.now();
    if (_lastLogged == null ||
        now.difference(_lastLogged!) > const Duration(seconds: 5)) {
      _lastLogged = now;
      unawaited(
        Supabase.instance.client
            .from('security_violations')
            .insert({
              'student_id': user.id,
              'kind': kind,
              'platform': _platform,
            })
            .then((_) {})
            .catchError((Object _) {}),
      );
    }
    _showWarning(user, kind);
  }

  static void _showWarning(AppUser user, String kind) {
    final context = epsilonNavigatorKey.currentContext;
    if (_showing || context == null) return;
    _showing = true;
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) => CaptureWarningDialog(
          name: user.name,
          phone: user.phone,
          recording: kind == 'recording',
        ),
      ).whenComplete(() => _showing = false),
    );
  }
}

class CaptureWarningDialog extends StatelessWidget {
  const CaptureWarningDialog({
    required this.name,
    required this.phone,
    this.recording = false,
    super.key,
  });

  final String name;
  final String phone;
  final bool recording;

  @override
  Widget build(BuildContext context) {
    const red = Color(0xFFDC2626);
    return PopScope(
      canPop: false,
      child: Dialog(
        insetPadding: const EdgeInsets.all(22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 96,
                height: 96,
                decoration: const BoxDecoration(
                  color: Color(0xFFFEE2E2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.warning_amber_rounded,
                  color: red,
                  size: 62,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'إنذار',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  color: red,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 14,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF6F9FE),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Text(
                      name.isEmpty ? 'الطالب' : name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        color: Eps.ink,
                      ),
                    ),
                    if (phone.isNotEmpty)
                      Text(
                        phone,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Eps.blue,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                recording
                    ? 'أنتم تقومون بعمل مخالف لشروط التطبيق: تسجيل الشاشة ممنوع.'
                    : 'أنتم تقومون بعمل مخالف لشروط التطبيق: تصوير الشاشة ممنوع.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  height: 1.5,
                  fontWeight: FontWeight.w800,
                  color: Eps.ink,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'تم تسجيل هذه المخالفة لدى الإدارة، وتكرارها قد يؤدي إلى إيقاف حسابك.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.5, color: Eps.muted),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 58,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: red,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.warning_rounded, size: 26),
                  label: const Text(
                    'فهمت الإنذار',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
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
