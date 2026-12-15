part of '../main.dart';

/// The iPhone number pad has no "Done" key, so the keyboard could not be
/// closed and it hid the buttons below the field. A tap outside any field now
/// closes the keyboard everywhere, and on iPhone a «تم» bar sits on top of
/// the keyboard.
class KeyboardDismissArea extends StatelessWidget {
  const KeyboardDismissArea({required this.child, super.key});

  final Widget child;

  static void close() => FocusManager.instance.primaryFocus?.unfocus();

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final showBar =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS && keyboard > 0;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: close,
            child: child,
          ),
        ),
        if (showBar)
          Positioned(
            left: 0,
            right: 0,
            bottom: keyboard,
            child: Material(
              color: const Color(0xFFF1F3F7),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: Color(0xFFD5DAE3))),
                ),
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: close,
                  child: const Text(
                    'تم',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Eps.blue,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
