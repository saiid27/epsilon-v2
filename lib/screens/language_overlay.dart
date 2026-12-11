part of '../main.dart';

/// Puts the Ar / Fr switch at the top of the first screens (splash, welcome,
/// login and sign-up), so a visitor can choose the language before signing in.
class LanguageOverlay extends StatelessWidget {
  const LanguageOverlay({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        Positioned(
          top: MediaQuery.paddingOf(context).top + 6,
          right: 12,
          child: const LanguageToggle(),
        ),
      ],
    );
  }
}

/// Two blue pills: Ar and Fr. The chosen language is filled.
class LanguageToggle extends StatelessWidget {
  const LanguageToggle({super.key});

  static const _blue = Color(0xFF1747D6);

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final current = store.languageCode;
    Widget pill(String code, String label) {
      final selected = current == code;
      return GestureDetector(
        onTap: () => store.setLanguageCode(code),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? _blue : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _blue, width: 1.2),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: selected ? Colors.white : _blue,
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [pill('ar', 'Ar'), pill('fr', 'Fr')],
    );
  }
}
