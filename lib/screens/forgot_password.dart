part of '../main.dart';

/// Password recovery in three steps (Figma: forgot, forgotOtp, newPassword).
/// Uses the same store calls as before: sendPasswordResetEmail and
/// resetPasswordWithCode.
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  static const codeLength = 6;
  static const resendSeconds = 60;

  final phoneController = TextEditingController();
  final codeController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();
  final codeFocus = FocusNode();
  int step = 0;
  String? message;
  bool success = false;
  bool sending = false;
  int resendLeft = 0;
  Timer? resendTimer;

  @override
  void initState() {
    super.initState();
    codeController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    resendTimer?.cancel();
    phoneController.dispose();
    codeController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();
    codeFocus.dispose();
    super.dispose();
  }

  void startResendTimer() {
    resendTimer?.cancel();
    setState(() => resendLeft = resendSeconds);
    resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || resendLeft <= 1) {
        timer.cancel();
        if (mounted) {
          setState(() => resendLeft = 0);
        }
        return;
      }
      setState(() => resendLeft -= 1);
    });
  }

  void fail(String text) => setState(() {
    success = false;
    message = text;
  });

  Future<void> sendCode(SchoolStore store) async {
    final phone = phoneController.text.trim();
    if (phone.isEmpty) {
      fail(
        tr('أدخل رقم الهاتف أولا.', 'Saisis d’abord ton numéro de téléphone.'),
      );
      return;
    }
    setState(() {
      sending = true;
      message = null;
    });
    try {
      await store.sendPasswordResetEmail(phone);
      if (!mounted) {
        return;
      }
      setState(() {
        step = 1;
        success = true;
        message = null;
      });
      startResendTimer();
      codeFocus.requestFocus();
    } on Object catch (error) {
      if (mounted) {
        fail(
          tr(
            'تعذر إرسال الرمز: ${friendlyApiError(error)}',
            'Impossible d’envoyer le code : ${friendlyApiError(error)}',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => sending = false);
      }
    }
  }

  void confirmCode() {
    if (codeController.text.trim().length != codeLength) {
      fail(
        tr(
          'أدخل رمز التحقق المكون من $codeLength أرقام.',
          'Saisis le code de vérification à $codeLength chiffres.',
        ),
      );
      return;
    }
    setState(() {
      step = 2;
      message = null;
    });
  }

  Future<void> resetPassword(SchoolStore store) async {
    final password = passwordController.text;
    if (password.length < 6) {
      fail(
        tr(
          'كلمة المرور يجب أن تكون 6 أحرف أو أرقام على الأقل.',
          'Le mot de passe doit contenir au moins 6 caractères ou chiffres.',
        ),
      );
      return;
    }
    if (password != confirmPasswordController.text) {
      fail(
        tr(
          'تأكيد كلمة المرور غير مطابق.',
          'La confirmation ne correspond pas au mot de passe.',
        ),
      );
      return;
    }
    setState(() {
      sending = true;
      message = null;
    });
    try {
      await store.resetPasswordWithCode(
        phone: phoneController.text.trim(),
        code: codeController.text.trim(),
        newPassword: password,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        success = true;
        message = tr(
          'تم تغيير كلمة المرور بنجاح. يمكنك تسجيل الدخول الآن.',
          'Mot de passe modifié avec succès. Tu peux te connecter maintenant.',
        );
      });
      await Future<void>.delayed(const Duration(milliseconds: 1600));
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on Object catch (error) {
      if (mounted) {
        fail(
          tr(
            'تعذر تغيير كلمة المرور: ${friendlyApiError(error)}',
            'Impossible de modifier le mot de passe : ${friendlyApiError(error)}',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => sending = false);
      }
    }
  }

  void back() {
    if (step == 0) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {
      step -= 1;
      message = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);

    const subStyle = TextStyle(fontSize: 9, color: Eps.muted, height: 1.8);
    final (IconData icon, String title, Widget subtitle) = switch (step) {
      0 => (
        Icons.lock_outline_rounded,
        tr('نسيت كلمة المرور؟', 'Mot de passe oublié ?'),
        Text(
          tr(
            'أدخل رقم هاتفك وسنرسل إليك رمزاً لاستعادة حسابك.',
            'Saisis ton numéro et nous t’enverrons un code pour récupérer ton compte.',
          ),
          textAlign: TextAlign.center,
          style: subStyle,
        ),
      ),
      1 => (
        Icons.chat_bubble_outline_rounded,
        tr('تحقق من رقمك', 'Vérifie ton numéro'),
        Column(
          children: [
            Text(
              tr(
                'أرسلنا رمزاً من $codeLength أرقام إلى',
                'Nous avons envoyé un code à $codeLength chiffres au',
              ),
              textAlign: TextAlign.center,
              style: subStyle,
            ),
            Text(
              '+222 ${phoneController.text.trim()}',
              textDirection: TextDirection.ltr,
              style: subStyle.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
      _ => (
        Icons.check_rounded,
        tr('أنشئ كلمة مرور جديدة', 'Crée un nouveau mot de passe'),
        Text(
          tr(
            'اختر كلمة مرور قوية ومختلفة عن كلمات المرور السابقة.',
            'Choisis un mot de passe solide, différent des précédents.',
          ),
          textAlign: TextAlign.center,
          style: subStyle,
        ),
      ),
    };

    return PopScope(
      canPop: step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          back();
        }
      },
      child: Scaffold(
        backgroundColor: Eps.bg,
        body: SafeArea(
          child: Stack(
            children: [
              ListView(
                padding: const EdgeInsets.fromLTRB(22, 92, 22, 32),
                children: [
                  Center(
                    child: Container(
                      width: 67,
                      height: 67,
                      decoration: BoxDecoration(
                        color: Eps.blueSoft,
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: const [
                          BoxShadow(color: Color(0xFFF4F8FF), spreadRadius: 10),
                        ],
                      ),
                      child: Icon(icon, color: Eps.blue, size: 28),
                    ),
                  ),
                  const SizedBox(height: 26),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w400,
                      color: Eps.ink,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 3),
                  subtitle,
                  KeyedSubtree(
                    key: ValueKey(step),
                    child: switch (step) {
                      0 => phoneStep(store),
                      1 => codeStep(store),
                      _ => passwordStep(store),
                    },
                  ),
                  if (message != null)
                    success
                        ? Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              message!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Eps.greenInk,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          )
                        : AuthErrorText(message!),
                ],
              ),
              if (step < 2)
                Positioned(
                  top: 17,
                  left: 18,
                  child: AuthBackButton(onTap: back),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget phoneStep(SchoolStore store) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuthLabel(tr('رقم الهاتف', 'Numéro de téléphone'), top: 35),
        EpsPhoneField(
          controller: phoneController,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => sendCode(store),
        ),
        const SizedBox(height: 20),
        EpsPrimaryButton(
          label: tr('إرسال رمز التحقق', 'Envoyer le code'),
          loading: sending,
          onPressed: () => sendCode(store),
        ),
      ],
    );
  }

  Widget codeStep(SchoolStore store) {
    final code = codeController.text;
    final hasError = message != null && !success;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 35),
        GestureDetector(
          onTap: () => codeFocus.requestFocus(),
          child: Stack(
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < codeLength; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Container(
                        width: 47,
                        height: 60,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: hasError
                              ? const Color(0xFFFFF5F6)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                            width: 1.5,
                            color: hasError
                                ? Eps.red
                                : i == code.length && codeFocus.hasFocus
                                ? Eps.blue
                                : const Color(0xFFDCE2EB),
                          ),
                          boxShadow:
                              !hasError &&
                                  i == code.length &&
                                  codeFocus.hasFocus
                              ? const [
                                  BoxShadow(
                                    color: Eps.blueSoft,
                                    spreadRadius: 3,
                                  ),
                                ]
                              : null,
                        ),
                        child: Text(
                          i < code.length ? code[i] : '',
                          style: const TextStyle(
                            fontFamily: Eps.fontNum,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Eps.blue,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Positioned.fill(
                child: Opacity(
                  opacity: 0,
                  child: TextField(
                    controller: codeController,
                    focusNode: codeFocus,
                    keyboardType: TextInputType.number,
                    maxLength: codeLength,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onSubmitted: (_) => confirmCode(),
                    decoration: const InputDecoration(counterText: ''),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),
        EpsPrimaryButton(
          label: tr('تحقق من الرمز', 'Vérifier le code'),
          onPressed: confirmCode,
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              tr('لم يصلك الرمز؟ ', 'Tu n’as pas reçu le code ? '),
              style: TextStyle(fontSize: 9, color: Eps.muted),
            ),
            if (resendLeft > 0) ...[
              Text(
                tr('إعادة الإرسال خلال ', 'Renvoyer dans '),
                style: TextStyle(fontSize: 9, color: Color(0xFF8992A3)),
              ),
              Text(
                '00:${resendLeft.toString().padLeft(2, '0')}',
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF8992A3),
                ),
              ),
            ] else
              GestureDetector(
                onTap: sending ? null : () => sendCode(store),
                child: Text(
                  tr('إعادة الإرسال الآن', 'Renvoyer maintenant'),
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: Eps.blue,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget passwordStep(SchoolStore store) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuthLabel(tr('كلمة المرور الجديدة', 'Nouveau mot de passe'), top: 35),
        EpsPasswordField(
          controller: passwordController,
          hint: tr('6 أحرف على الأقل', 'Au moins 6 caractères'),
          textInputAction: TextInputAction.next,
        ),
        AuthLabel(tr('تأكيد كلمة المرور', 'Confirmer le mot de passe')),
        EpsPasswordField(
          controller: confirmPasswordController,
          hint: tr('أعد كتابة كلمة المرور', 'Retape le mot de passe'),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => resetPassword(store),
        ),
        const SizedBox(height: 20),
        EpsPrimaryButton(
          label: tr('حفظ كلمة المرور', 'Enregistrer le mot de passe'),
          loading: sending,
          onPressed: () => resetPassword(store),
        ),
      ],
    );
  }
}
