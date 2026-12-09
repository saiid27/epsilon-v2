part of '../main.dart';

/// One built-in animated character, drawn in code: colors and hair style.
class _AvatarLook {
  const _AvatarLook({
    required this.skin,
    required this.hair,
    required this.hairStyle,
    required this.shirt,
    required this.background,
    this.glasses = false,
  });

  final Color skin;
  final Color hair;

  /// 0 short, 1 curly, 2 long, 3 cap.
  final int hairStyle;
  final Color shirt;
  final Color background;
  final bool glasses;
}

const List<_AvatarLook> _animatedLooks = [
  _AvatarLook(
    skin: Color(0xFFF1C7A5),
    hair: Color(0xFF2B1B12),
    hairStyle: 0,
    shirt: Color(0xFF2563EB),
    background: Color(0xFFDBEAFE),
  ),
  _AvatarLook(
    skin: Color(0xFFE0AC7E),
    hair: Color(0xFF111111),
    hairStyle: 1,
    shirt: Color(0xFF16A34A),
    background: Color(0xFFDCFCE7),
    glasses: true,
  ),
  _AvatarLook(
    skin: Color(0xFFC68642),
    hair: Color(0xFF3B2314),
    hairStyle: 2,
    shirt: Color(0xFFDB2777),
    background: Color(0xFFFCE7F3),
  ),
  _AvatarLook(
    skin: Color(0xFF8D5524),
    hair: Color(0xFF000000),
    hairStyle: 0,
    shirt: Color(0xFFF59E0B),
    background: Color(0xFFFEF3C7),
  ),
  _AvatarLook(
    skin: Color(0xFFF1C7A5),
    hair: Color(0xFFB45309),
    hairStyle: 3,
    shirt: Color(0xFF7C3AED),
    background: Color(0xFFEDE9FE),
  ),
  _AvatarLook(
    skin: Color(0xFFFFDBB4),
    hair: Color(0xFF6B4F2A),
    hairStyle: 1,
    shirt: Color(0xFF0891B2),
    background: Color(0xFFCFFAFE),
    glasses: true,
  ),
  _AvatarLook(
    skin: Color(0xFFE0AC7E),
    hair: Color(0xFF1F2937),
    hairStyle: 2,
    shirt: Color(0xFFE11D48),
    background: Color(0xFFFFE4E6),
  ),
  _AvatarLook(
    skin: Color(0xFFC68642),
    hair: Color(0xFF111827),
    hairStyle: 3,
    shirt: Color(0xFF2563EB),
    background: Color(0xFFE0E7FF),
  ),
];

/// A built-in animated student character: it bobs gently and blinks.
class AnimatedStudentAvatar extends StatefulWidget {
  const AnimatedStudentAvatar({required this.code, this.size = 66, super.key});

  /// Which character (index into the list above; wraps around).
  final int code;
  final double size;

  @override
  State<AnimatedStudentAvatar> createState() => _AnimatedStudentAvatarState();
}

class _AnimatedStudentAvatarState extends State<AnimatedStudentAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = _animatedLooks[widget.code % _animatedLooks.length];
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => CustomPaint(
          painter: _AvatarPainter(look, _controller.value),
        ),
      ),
    );
  }
}

class _AvatarPainter extends CustomPainter {
  _AvatarPainter(this.look, this.t);

  final _AvatarLook look;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final cx = s / 2;
    final headR = s * 0.2;
    final bob = sin(t * 2 * pi) * s * 0.025;
    final headCy = s * 0.42 + bob;

    canvas.drawRect(Offset.zero & size, Paint()..color = look.background);

    // Shoulders and neck, drawn first so the head sits over them.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - s * 0.3, s * 0.66 + bob * 0.5, s * 0.6, s * 0.5),
        Radius.circular(s * 0.25),
      ),
      Paint()..color = look.shirt,
    );
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(cx, headCy + headR * 0.8),
        width: s * 0.12,
        height: s * 0.14,
      ),
      Paint()..color = look.skin,
    );
    final hairPaint = Paint()..color = look.hair;
    if (look.hairStyle == 2) {
      // Long hair falls behind the head.
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx, headCy + headR * 0.35),
            width: headR * 2.5,
            height: headR * 2.6,
          ),
          Radius.circular(headR),
        ),
        hairPaint,
      );
    }

    canvas.drawCircle(Offset(cx, headCy), headR, Paint()..color = look.skin);

    final headRect = Rect.fromCircle(
      center: Offset(cx, headCy),
      radius: headR * 1.04,
    );
    switch (look.hairStyle) {
      case 0:
      case 2:
        canvas.drawArc(headRect, pi, pi, true, hairPaint);
      case 1:
        // Curly hair: a row of small curls around the top of the head.
        canvas.drawArc(headRect, pi, pi, true, hairPaint);
        for (var i = -3; i <= 3; i++) {
          final a = -pi / 2 + i * 0.42;
          canvas.drawCircle(
            Offset(cx + cos(a) * headR * 0.98, headCy + sin(a) * headR * 0.98),
            headR * 0.34,
            hairPaint,
          );
        }
      case 3:
        // Cap with a brim.
        final cap = Paint()..color = look.hair;
        canvas.drawArc(headRect, pi, pi, true, cap);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              cx - headR * 1.15,
              headCy - headR * 0.42,
              headR * 2.3,
              headR * 0.22,
            ),
            Radius.circular(headR * 0.1),
          ),
          cap,
        );
    }

    // Eyes blink briefly near the end of each cycle.
    final blink = t > 0.9 && t < 0.96 ? 0.12 : 1.0;
    final eyeY = headCy + headR * 0.02;
    final eyePaint = Paint()..color = const Color(0xFF1F2937);
    for (final dx in [-0.36, 0.36]) {
      canvas.save();
      canvas.translate(cx + headR * dx, eyeY);
      canvas.scale(1, blink);
      canvas.drawCircle(Offset.zero, headR * 0.09, eyePaint);
      canvas.restore();
    }

    final cheek = Paint()..color = const Color(0x55F472B6);
    canvas.drawCircle(
      Offset(cx - headR * 0.55, headCy + headR * 0.32),
      headR * 0.16,
      cheek,
    );
    canvas.drawCircle(
      Offset(cx + headR * 0.55, headCy + headR * 0.32),
      headR * 0.16,
      cheek,
    );

    canvas.drawPath(
      Path()
        ..moveTo(cx - headR * 0.3, headCy + headR * 0.4)
        ..quadraticBezierTo(
          cx,
          headCy + headR * 0.65,
          cx + headR * 0.3,
          headCy + headR * 0.4,
        ),
      Paint()
        ..color = const Color(0xFF7C2D12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = headR * 0.09
        ..strokeCap = StrokeCap.round,
    );

    if (look.glasses) {
      final frame = Paint()
        ..color = const Color(0xFF1F2937)
        ..style = PaintingStyle.stroke
        ..strokeWidth = headR * 0.08;
      for (final dx in [-0.36, 0.36]) {
        canvas.drawCircle(
          Offset(cx + headR * dx, eyeY),
          headR * 0.2,
          frame,
        );
      }
      canvas.drawLine(
        Offset(cx - headR * 0.16, eyeY),
        Offset(cx + headR * 0.16, eyeY),
        frame,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AvatarPainter old) =>
      old.t != t || old.look != look;
}

/// Asks the student to choose one of the built-in characters. Returns the
/// chosen index, or null if dismissed.
Future<int?> pickAnimatedAvatar(BuildContext context, int? current) {
  return showModalBottomSheet<int>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'اختر شخصيتك',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 4,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              children: [
                for (var i = 0; i < _animatedLooks.length; i++)
                  GestureDetector(
                    onTap: () => Navigator.of(sheet).pop(i),
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: i == current ? Eps.blue : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: AnimatedStudentAvatar(code: i, size: 72),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
