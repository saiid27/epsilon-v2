part of '../main.dart';

/// The signed-in student's name and phone drift slowly over a lesson video or
/// PDF. It cannot stop a screen recording (no browser allows that), but any
/// leaked copy shows who recorded it. It never catches taps.
class StudentWatermark extends StatefulWidget {
  const StudentWatermark({required this.child, super.key});

  final Widget child;

  @override
  State<StudentWatermark> createState() => _StudentWatermarkState();
}

class _StudentWatermarkState extends State<StudentWatermark>
    with SingleTickerProviderStateMixin {
  // One slow loop; the text visits a different spot every few seconds.
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 48),
  )..repeat();

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  String _label(BuildContext context) {
    final user = StoreScope.of(context).currentUser;
    if (user == null) return 'Epsilon Education';
    final name = user.name.trim();
    final phone = user.phone.trim();
    return [if (name.isNotEmpty) name, if (phone.isNotEmpty) phone].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final label = _label(context);
    return Stack(
      children: [
        Positioned.fill(child: widget.child),
        Positioned.fill(
          child: IgnorePointer(
            child: LayoutBuilder(
              builder: (context, box) => AnimatedBuilder(
                animation: _loop,
                builder: (context, _) {
                  final t = _loop.value * 2 * pi;
                  // Two slow waves of different speeds: the path never repeats
                  // within a short clip and covers the whole frame.
                  final x = 0.5 + 0.38 * sin(t * 3 + 0.7);
                  final y = 0.5 + 0.36 * sin(t * 5);
                  return Stack(
                    children: [
                      Positioned(
                        left: (box.maxWidth - 220) * x.clamp(0.0, 1.0),
                        top: (box.maxHeight - 40) * y.clamp(0.0, 1.0),
                        child: Transform.rotate(
                          angle: -0.18,
                          child: Text(
                            label,
                            textDirection: TextDirection.rtl,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              // Grey with a light halo: readable over a
                              // dark video and over a white PDF page.
                              color: const Color(
                                0xFF8A94A8,
                              ).withValues(alpha: 0.55),
                              shadows: [
                                Shadow(
                                  color: Colors.white.withValues(alpha: 0.4),
                                  blurRadius: 2,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}
