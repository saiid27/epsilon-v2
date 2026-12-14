part of '../main.dart';

/// How many students have the app open now, refreshed every half minute and
/// with a refresh button.
class AdminOnlineStudents extends StatefulWidget {
  const AdminOnlineStudents({super.key});

  @override
  State<AdminOnlineStudents> createState() => _AdminOnlineStudentsState();
}

class _AdminOnlineStudentsState extends State<AdminOnlineStudents> {
  ({int now, int hour, int today})? counts;
  DateTime? updatedAt;
  bool loading = false;
  String error = '';
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    if (loading || !mounted) return;
    setState(() => loading = true);
    try {
      final c = await LearnScope.read(context).repo.onlineStudents();
      if (!mounted) return;
      setState(() {
        counts = c;
        updatedAt = DateTime.now();
        error = '';
      });
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = counts;
    String two(int v) => v.toString().padLeft(2, '0');
    final t = updatedAt;
    Widget stat(String value, String label) => Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: Eps.ink,
            ),
          ),
          Text(label, style: const TextStyle(fontSize: 10, color: Eps.muted)),
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(Eps.radius),
        boxShadow: Eps.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: Color(0xFF16A34A),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'الطلاب المتصلون الآن',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
                ),
              ),
              if (loading)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                IconButton(
                  tooltip: 'تحديث',
                  onPressed: load,
                  icon: const Icon(Icons.refresh_rounded, color: Eps.blue),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            c == null ? '—' : '${c.now}',
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w900,
              color: Color(0xFF16A34A),
            ),
          ),
          const Text(
            'فتحوا التطبيق خلال آخر 5 دقائق',
            style: TextStyle(fontSize: 10, color: Eps.muted),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              stat(c == null ? '—' : '${c.hour}', 'آخر ساعة'),
              stat(c == null ? '—' : '${c.today}', 'اليوم'),
            ],
          ),
          if (error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                error,
                style: const TextStyle(fontSize: 10, color: Eps.red),
              ),
            ),
          if (t != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'آخر تحديث: ${two(t.hour)}:${two(t.minute)}:${two(t.second)} · يتحدث تلقائياً كل 30 ثانية',
                style: const TextStyle(fontSize: 9, color: Eps.muted),
              ),
            ),
        ],
      ),
    );
  }
}
