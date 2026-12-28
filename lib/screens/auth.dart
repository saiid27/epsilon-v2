part of '../main.dart';

// Exact values come from the Figma Make design (`.auth-*` rules).
const _authFieldBorder = Color(0xFFDFE4ED);
const _authIconColor = Color(0xFF8A94A6);
const _placeholder = Color(0xFFA9A9A9);

/// Login / signup entry screen (Figma: login, signup).
class AuthScreen extends StatefulWidget {
  const AuthScreen({required this.backendStatus, super.key});

  final BackendBootstrap backendStatus;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool registerMode = false;

  /// Signup from "أنشئ حساباً مجانياً": details only, free plan.
  bool freeSignup = false;

  void setMode(bool register, {bool free = false}) => setState(() {
    registerMode = register;
    freeSignup = register && free;
  });

  @override
  Widget build(BuildContext context) {
    return LanguageOverlay(
      child: Scaffold(
        backgroundColor: Eps.bg,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Stack(
                children: [
                  ListView(
                    padding: const EdgeInsets.fromLTRB(22, 0, 22, 57),
                    children: [
                      if (registerMode && freeSignup)
                        AuthHeader(
                          title: tr(
                            'أنشئ حساباً مجانياً',
                            'Crée un compte gratuit',
                          ),
                          subtitle: tr(
                            'معلوماتك فقط، وابدأ فوراً',
                            'Quelques informations, et c’est parti',
                          ),
                          compact: true,
                        )
                      else if (registerMode)
                        AuthHeader(
                          title: tr('أنشئ حسابك', 'Crée ton compte'),
                          subtitle: tr(
                            'معلوماتك، ثم اختر قسمك وموادك وادفع',
                            'Tes informations, puis choisis ta section, tes matières et paie',
                          ),
                          compact: true,
                        )
                      else
                        AuthHeader(
                          title: tr('مرحباً بعودتك', 'Bon retour parmi nous'),
                          subtitle: tr(
                            'سجّل الدخول لمتابعة رحلتك التعليمية',
                            'Connecte-toi pour continuer ton parcours',
                          ),
                        ),
                      if (registerMode && freeSignup) ...[
                        const FreePlanStrip(),
                        const SizedBox(height: 14),
                        const RegisterCard(
                          key: ValueKey('register-free'),
                          free: true,
                        ),
                        // Approved student reviews, right under the free signup.
                        if (widget.backendStatus.isReady)
                          const StudentReviews(),
                      ] else if (registerMode)
                        const RegisterCard(key: ValueKey('register'))
                      else
                        const LoginCard(key: ValueKey('login')),
                      const SizedBox(height: 17),
                      AuthSwitchLine(
                        question: registerMode
                            ? tr('لديك حساب بالفعل؟', 'Tu as déjà un compte ?')
                            : tr('ليس لديك حساب؟', 'Tu n’as pas de compte ?'),
                        action: registerMode
                            ? tr('تسجيل الدخول', 'Se connecter')
                            : tr('أنشئ حساباً', 'Créer un compte'),
                        onTap: () => setMode(!registerMode),
                      ),
                      // Without internet the student can still open the
                      // videos and files saved on the phone.
                      if (!registerMode && !kIsWeb) ...[
                        const SizedBox(height: 10),
                        Center(
                          child: TextButton.icon(
                            onPressed: () =>
                                pushPage(context, const DownloadsLogPage()),
                            icon: const Icon(
                              Icons.download_for_offline_rounded,
                              size: 18,
                            ),
                            label: Text(
                              tr(
                                'التنزيلات (بدون إنترنت)',
                                'Téléchargements (hors ligne)',
                              ),
                            ),
                          ),
                        ),
                      ],
                      // The free signup card is for the login page only.
                      if (!registerMode) ...[
                        const SizedBox(height: 17),
                        AuthFreeCard(onCreate: () => setMode(true, free: true)),
                        if (widget.backendStatus.isReady)
                          const StudentReviews(),
                      ],
                    ],
                  ),
                  if (registerMode)
                    Positioned(
                      top: 17,
                      left: 18,
                      child: AuthBackButton(onTap: () => setMode(false)),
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

/// 38x38 back button on auth screens (`.auth-back`), always at the left.
class AuthBackButton extends StatelessWidget {
  const AuthBackButton({required this.onTap, super.key});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: EpsIconButton(
        icon: Icons.arrow_back_rounded,
        tooltip: tr('رجوع', 'Retour'),
        size: 38,
        radius: 12,
        iconSize: 20,
        onTap: onTap,
      ),
    );
  }
}

class AuthHeader extends StatelessWidget {
  const AuthHeader({
    required this.title,
    required this.subtitle,
    this.compact = false,
    super.key,
  });

  final String title;
  final String subtitle;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        top: compact ? 10 : 16,
        bottom: compact ? 20 : 27,
      ),
      child: Column(
        children: [
          EpsLogo(
            size: compact ? 75 : 108,
            shadow: compact
                ? const BoxShadow(
                    color: Color(0x24173B8A),
                    blurRadius: 16,
                    offset: Offset(0, 5),
                  )
                : const BoxShadow(
                    color: Color(0x22173B8A),
                    blurRadius: 22,
                    offset: Offset(0, 8),
                  ),
          ),
          SizedBox(height: compact ? 8 : 25),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: compact ? 19 : 23,
              fontWeight: FontWeight.w400,
              color: Eps.ink,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 9, color: Eps.muted, height: 1.8),
          ),
        ],
      ),
    );
  }
}

class AuthSwitchLine extends StatelessWidget {
  const AuthSwitchLine({
    required this.question,
    required this.action,
    required this.onTap,
    super.key,
  });

  final String question;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          '$question ',
          style: const TextStyle(color: Eps.muted, fontSize: 9, height: 1.5),
        ),
        GestureDetector(
          onTap: onTap,
          child: Text(
            action,
            style: const TextStyle(
              color: Eps.blue,
              fontSize: 9,
              fontWeight: FontWeight.w800,
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }
}

/// Field label (`.auth-form > label`): 9px bold with 3px side margin.
class AuthLabel extends StatelessWidget {
  const AuthLabel(this.text, {this.top = 0, this.trailing, super.key});

  final String text;
  final double top;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(3, top, 3, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: Eps.ink,
                height: 1.5,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

final _digits = RegExp(r'[0-9\u0660-\u0669\u06F0-\u06F9]');

/// Blocks digits (Latin and Arabic) in a person's name, typed or pasted.
final nameInputFormatter = FilteringTextInputFormatter.deny(_digits);

bool nameHasDigits(String name) => _digits.hasMatch(name);

/// Bordered input box (`.auth-field`) with optional error state.
class AuthField extends StatefulWidget {
  const AuthField({
    required this.controller,
    this.hint,
    this.leading,
    this.trailing,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.onSubmitted,
    this.inputFormatters,
    this.error,
    this.height = 50,
    this.ltr = false,
    this.textStyle,
    super.key,
  });

  final TextEditingController controller;
  final String? hint;
  final Widget? leading;
  final Widget? trailing;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? inputFormatters;
  final String? error;
  final double height;
  final bool ltr;
  final TextStyle? textStyle;

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  final focus = FocusNode();

  @override
  void initState() {
    super.initState();
    focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasError = widget.error != null;
    final focused = focus.hasFocus;
    final iconColor = focused && !hasError ? Eps.blue : _authIconColor;
    final style =
        widget.textStyle ??
        const TextStyle(fontSize: 10, color: Eps.ink, height: 1.5);
    final field = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      height: widget.height,
      padding: const EdgeInsets.symmetric(horizontal: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasError
              ? Eps.red
              : focused
              ? Eps.blue2
              : _authFieldBorder,
        ),
        boxShadow: hasError
            ? const [BoxShadow(color: Color(0xFFFFF0F1), spreadRadius: 3)]
            : focused
            ? const [BoxShadow(color: Eps.blueSoft, spreadRadius: 3)]
            : null,
      ),
      child: IconTheme.merge(
        data: IconThemeData(color: iconColor, size: 18),
        child: Row(
          children: [
            if (widget.leading != null) ...[
              widget.leading!,
              const SizedBox(width: 9),
            ],
            Expanded(
              child: TextField(
                controller: widget.controller,
                focusNode: focus,
                obscureText: widget.obscure,
                keyboardType: widget.keyboardType,
                textInputAction: widget.textInputAction,
                onSubmitted: widget.onSubmitted,
                inputFormatters: widget.inputFormatters,
                textAlign: widget.ltr ? TextAlign.left : TextAlign.start,
                style: style,
                cursorColor: Eps.blue,
                decoration: InputDecoration(
                  isCollapsed: true,
                  filled: false,
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                  hintText: widget.hint,
                  hintStyle: style.copyWith(color: _placeholder),
                ),
              ),
            ),
            if (widget.trailing != null) ...[
              const SizedBox(width: 9),
              widget.trailing!,
            ],
          ],
        ),
      ),
    );
    if (!hasError) {
      return field;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        field,
        Padding(
          padding: const EdgeInsets.fromLTRB(3, 3, 3, 3),
          child: Text(
            widget.error!,
            style: const TextStyle(fontSize: 7, color: Eps.red, height: 1.5),
          ),
        ),
      ],
    );
  }
}

/// Phone field with `+222` on the right (`.phone-field`).
class EpsPhoneField extends StatelessWidget {
  const EpsPhoneField({
    required this.controller,
    this.textInputAction,
    this.onSubmitted,
    this.errorText,
    this.height = 50,
    super.key,
  });

  final TextEditingController controller;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final String? errorText;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: AuthField(
        controller: controller,
        hint: 'XX XX XX XX',
        height: height,
        ltr: true,
        error: errorText,
        keyboardType: TextInputType.phone,
        textInputAction: textInputAction,
        onSubmitted: onSubmitted,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(8),
        ],
        textStyle: const TextStyle(
          fontFamily: Eps.fontNum,
          fontSize: 10,
          letterSpacing: 1,
          color: Eps.ink,
          height: 1.5,
        ),
        trailing: Container(
          padding: EdgeInsets.only(left: 10),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: Eps.line)),
          ),
          child: Text(
            '+222',
            style: TextStyle(
              fontFamily: Eps.fontNum,
              color: Eps.blue,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ),
      ),
    );
  }
}

/// Password field with lock icon and visibility toggle (`PasswordInput`).
class EpsPasswordField extends StatefulWidget {
  const EpsPasswordField({
    required this.controller,
    this.hint,
    this.textInputAction,
    this.onSubmitted,
    this.errorText,
    this.height = 50,
    super.key,
  });

  final TextEditingController controller;
  final String? hint;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final String? errorText;
  final double height;

  @override
  State<EpsPasswordField> createState() => _EpsPasswordFieldState();
}

class _EpsPasswordFieldState extends State<EpsPasswordField> {
  bool obscure = true;

  @override
  Widget build(BuildContext context) {
    return AuthField(
      controller: widget.controller,
      hint: widget.hint ?? tr('أدخل كلمة المرور', 'Saisis le mot de passe'),
      height: widget.height,
      obscure: obscure,
      error: widget.errorText,
      textInputAction: widget.textInputAction,
      onSubmitted: widget.onSubmitted,
      leading: const Icon(Icons.lock_outline_rounded),
      trailing: GestureDetector(
        onTap: () => setState(() => obscure = !obscure),
        child: Icon(
          obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          color: const Color(0xFF8C95A7),
          size: 18,
          semanticLabel: tr(
            'إظهار أو إخفاء كلمة المرور',
            'Afficher ou masquer le mot de passe',
          ),
        ),
      ),
    );
  }
}

class AuthErrorText extends StatelessWidget {
  const AuthErrorText(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Eps.red, fontSize: 9, height: 1.5),
      ),
    );
  }
}

class LoginCard extends StatefulWidget {
  const LoginCard({super.key});

  @override
  State<LoginCard> createState() => _LoginCardState();
}

class _LoginCardState extends State<LoginCard> {
  final phoneController = TextEditingController();
  final passwordController = TextEditingController();
  String? error;
  bool submitted = false;
  bool submitting = false;

  @override
  void initState() {
    super.initState();
    passwordController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    phoneController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  bool get phoneInvalid => phoneController.text.trim().length != 8;

  bool get passwordInvalid => passwordController.text.length < 6;

  Future<void> submit() async {
    setState(() => submitted = true);
    if (phoneInvalid || passwordInvalid) {
      return;
    }
    final store = StoreScope.of(context);
    setState(() => submitting = true);
    final ok = await store.login(phoneController.text, passwordController.text);
    if (!mounted) {
      return;
    }
    setState(() {
      submitting = false;
      error = ok
          ? null
          : store.lastError?.replaceFirst('ApiException: ', '') ??
                tr('بيانات الدخول غير صحيحة.', 'Identifiants incorrects.');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            AuthLabel(tr('رقم الهاتف', 'Numéro de téléphone')),
            Positioned(
              left: -3,
              top: -37,
              child: LoginMascot(shy: passwordController.text.isNotEmpty),
            ),
          ],
        ),
        EpsPhoneField(
          controller: phoneController,
          textInputAction: TextInputAction.next,
          errorText: submitted && phoneInvalid
              ? tr(
                  'أدخل رقم هاتف صحيحاً من 8 أرقام',
                  'Saisis un numéro valide à 8 chiffres',
                )
              : null,
        ),
        AuthLabel(
          tr('كلمة المرور', 'Mot de passe'),
          top: 14,
          trailing: GestureDetector(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ForgotPasswordPage()),
            ),
            child: Text(
              tr('نسيت كلمة المرور؟', 'Mot de passe oublié ?'),
              style: TextStyle(
                color: Eps.blue,
                fontSize: 8,
                fontWeight: FontWeight.w700,
                height: 1.5,
              ),
            ),
          ),
        ),
        EpsPasswordField(
          controller: passwordController,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => submit(),
          errorText: submitted && passwordInvalid
              ? tr(
                  'كلمة المرور مطلوبة (6 أحرف على الأقل)',
                  'Mot de passe requis (au moins 6 caractères)',
                )
              : null,
        ),
        if (error != null) AuthErrorText(error!),
        const SizedBox(height: 24),
        EpsPrimaryButton(
          label: tr('تسجيل الدخول', 'Se connecter'),
          loading: submitting,
          onPressed: submit,
        ),
      ],
    );
  }
}

/// Character above the login form that covers its eyes while the password is
/// typed (`.login-mascot`, 58x43).
class LoginMascot extends StatelessWidget {
  const LoginMascot({required this.shy, super.key});

  final bool shy;

  @override
  Widget build(BuildContext context) {
    const duration = Duration(milliseconds: 250);
    Widget eye() => AnimatedOpacity(
      duration: duration,
      opacity: shy ? 0 : 1,
      child: Container(
        width: 5,
        height: 6,
        decoration: const BoxDecoration(
          color: Color(0xFF283044),
          borderRadius: BorderRadius.all(Radius.elliptical(2.5, 3)),
        ),
      ),
    );
    Widget hand(double turn, double dx) => AnimatedOpacity(
      duration: duration,
      opacity: shy ? 1 : 0,
      child: AnimatedContainer(
        duration: duration,
        transform: shy
            ? (Matrix4.translationValues(dx, 0, 0)..rotateZ(turn))
            : Matrix4.identity(),
        width: 18,
        height: 9,
        decoration: BoxDecoration(
          color: const Color(0xFFF7CF7D),
          borderRadius: BorderRadius.circular(9),
        ),
      ),
    );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
        width: 58,
        height: 43,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              right: 0,
              top: -2,
              child: Transform.rotate(
                angle: 0.384,
                child: Container(
                  width: 17,
                  height: 21,
                  decoration: const BoxDecoration(
                    color: Color(0xFFE5AA3E),
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(12),
                      bottom: Radius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 6,
              bottom: 0,
              child: Container(
                width: 46,
                height: 40,
                clipBehavior: Clip.antiAlias,
                decoration: const BoxDecoration(
                  color: Color(0xFFDDA340),
                  borderRadius: BorderRadius.vertical(
                    top: Radius.elliptical(22, 19),
                    bottom: Radius.elliptical(21, 18),
                  ),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      bottom: 5,
                      child: Container(
                        decoration: const BoxDecoration(
                          color: Color(0xFFF0BD56),
                          borderRadius: BorderRadius.vertical(
                            top: Radius.elliptical(22, 19),
                            bottom: Radius.elliptical(21, 16),
                          ),
                        ),
                      ),
                    ),
                    Positioned(left: 11, top: 14, child: eye()),
                    Positioned(right: 11, top: 14, child: eye()),
                    Positioned(
                      left: 19,
                      bottom: 10,
                      child: Container(
                        width: 8,
                        height: 4,
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: Color(0xFF8E5D28),
                              width: 2,
                            ),
                          ),
                          borderRadius: BorderRadius.all(
                            Radius.elliptical(4, 2),
                          ),
                        ),
                      ),
                    ),
                    Positioned(left: -2, top: 12, child: hand(0.227, 8)),
                    Positioned(right: -2, top: 12, child: hand(-0.227, -8)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Free plan summary shown at the top of the free signup form.
class FreePlanStrip extends StatelessWidget {
  const FreePlanStrip({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Eps.greenSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFB5E6CF)),
      ),
      child: Row(
        children: [
          Icon(Icons.card_giftcard_rounded, color: Eps.greenInk, size: 24),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('الخطة المجانية', 'Formule gratuite'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Eps.greenInk,
                  ),
                ),
                Text(
                  tr(
                    'البث المباشر المجاني • ملفات PDF مختارة',
                    'Diffusion en direct gratuite • PDF sélectionnés',
                  ),
                  style: TextStyle(fontSize: 9, color: Eps.ink),
                ),
              ],
            ),
          ),
          EpsBadge(tr('مجاناً', 'Gratuit'), tone: EpsTone.green),
        ],
      ),
    );
  }
}

/// Signup form. Paid (default): details, then section and subjects, then
/// payment; the account is created when the receipt is sent. Free: details
/// only, verified by SMS code.
class RegisterCard extends StatefulWidget {
  const RegisterCard({this.free = false, super.key});

  final bool free;

  @override
  State<RegisterCard> createState() => _RegisterCardState();
}

class _RegisterCardState extends State<RegisterCard> {
  final nameController = TextEditingController();
  final phoneController = TextEditingController();
  final whatsappController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();
  final referralController = TextEditingController();
  bool submitted = false;
  String? error;

  /// The number already belongs to an account; checked as soon as all 8
  /// digits are typed, and again on submit.
  bool phoneTaken = false;
  String checkedPhone = '';

  // Free accounts choose their faculty and section: they see only those.
  List<EpsFaculty> faculties = [];
  String? facultyName;
  String? courseId;

  @override
  void initState() {
    super.initState();
    phoneController.addListener(checkPhone);
    if (widget.free) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          final list = await LearnScope.read(context).repo.approvedFaculties();
          if (mounted) setState(() => faculties = list);
        } on Object {
          // The list stays empty: the student sees a message.
        }
      });
    }
  }

  Future<void> checkPhone() async {
    final phone = phoneController.text.trim();
    if (phone.length != 8) {
      if (phoneTaken) {
        setState(() => phoneTaken = false);
      }
      return;
    }
    if (phone == checkedPhone) {
      return;
    }
    checkedPhone = phone;
    try {
      final taken = await StoreScope.of(context).phoneTaken(phone);
      if (mounted && phoneController.text.trim() == phone) {
        setState(() => phoneTaken = taken);
      }
    } on Object {
      // Checked again on submit.
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    phoneController.dispose();
    whatsappController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();
    referralController.dispose();
    super.dispose();
  }

  bool get nameInvalid {
    final name = nameController.text.trim();
    return name.isEmpty || nameHasDigits(name);
  }

  bool get phoneInvalid => phoneController.text.trim().length != 8;

  /// WhatsApp is required: at least 8 digits so the admin can reach the
  /// student.
  bool get whatsappInvalid =>
      whatsappController.text.replaceAll(RegExp(r'\D'), '').length < 8;
  bool get passwordInvalid => passwordController.text.length < 6;
  bool get confirmInvalid =>
      confirmPasswordController.text != passwordController.text;

  bool sending = false;

  Future<void> submit() async {
    final store = StoreScope.of(context);
    setState(() {
      submitted = true;
      error = null;
    });
    if (nameInvalid ||
        phoneInvalid ||
        whatsappInvalid ||
        passwordInvalid ||
        confirmInvalid) {
      return;
    }
    if (widget.free && (facultyName == null || courseId == null)) {
      setState(
        () => error = tr(
          'اختر الكلية والقسم أولاً.',
          'Choisis d’abord la faculté et la section.',
        ),
      );
      return;
    }
    setState(() => sending = true);
    try {
      final phone = phoneController.text.trim();
      phoneTaken = await store.phoneTaken(phone);
      checkedPhone = phone;
      if (phoneTaken || !mounted) {
        return;
      }
      if (!widget.free) {
        // Paid signup: keep the details and go pick subjects; the account is
        // created with the payment.
        final learn = LearnScope.read(context);
        learn.signupDraft = (
          name: nameController.text.trim(),
          phone: phone,
          password: passwordController.text,
          referral: referralController.text.trim(),
          whatsapp: whatsappController.text.trim(),
        );
        learn.cart.clear();
        unawaited(learn.loadCatalog());
        Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const SectionsScreen()));
        return;
      }
      await store.registerFreeStudent(
        name: nameController.text.trim(),
        phone: phoneController.text.trim(),
        password: passwordController.text,
        referral: referralController.text.trim(),
        whatsapp: whatsappController.text.trim(),
        faculty: facultyName ?? '',
        // tr('أخرى', 'Autre') keeps the student on the whole app, locked until paid.
        courseId: courseId == 'other' ? '' : (courseId ?? ''),
      );
      if (!mounted) {
        return;
      }
      // A free account is active at once: sign in and enter the app.
      final signedIn = await store.login(
        phoneController.text.trim(),
        passwordController.text,
      );
      if (!mounted) {
        return;
      }
      if (signedIn) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      } else {
        setState(
          () => error =
              store.lastError ??
              tr(
                'تم إنشاء الحساب، لكن تعذر الدخول. جرّب تسجيل الدخول بالرقم وكلمة المرور.',
                'Compte créé, mais connexion impossible. Essaie de te connecter avec ton numéro et ton mot de passe.',
              ),
        );
      }
    } on Object catch (e) {
      setState(() => error = friendlyApiError(e));
    } finally {
      if (mounted) {
        setState(() => sending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuthLabel(tr('الاسم الكامل', 'Nom complet')),
        AuthField(
          controller: nameController,
          height: 44,
          hint: tr('مثال: محمد الأمين', 'Exemple : Mohamed El Amine'),
          textInputAction: TextInputAction.next,
          leading: const Icon(Icons.person_outline_rounded),
          inputFormatters: [nameInputFormatter],
          error: submitted && nameInvalid
              ? (nameHasDigits(nameController.text)
                    ? tr(
                        'الاسم لا يجب أن يحتوي على أرقام',
                        'Le nom ne doit pas contenir de chiffres',
                      )
                    : tr('الاسم الكامل مطلوب', 'Le nom complet est requis'))
              : null,
        ),
        AuthLabel(tr('رقم الهاتف', 'Numéro de téléphone'), top: 7),
        EpsPhoneField(
          controller: phoneController,
          height: 44,
          textInputAction: TextInputAction.next,
          errorText: phoneTaken
              ? tr(
                  'هذا الرقم مسجل مسبقاً. سجّل الدخول بدلاً من ذلك.',
                  'Ce numéro est déjà enregistré. Connecte-toi plutôt.',
                )
              : submitted && phoneInvalid
              ? tr('رقم الهاتف غير مكتمل', 'Numéro de téléphone incomplet')
              : null,
        ),
        AuthLabel(tr('رقم الواتساب', 'Numéro WhatsApp'), top: 7),
        AuthField(
          controller: whatsappController,
          height: 44,
          hint: tr('مثال: 22012345', 'Exemple : 22012345'),
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          ltr: true,
          leading: const Icon(Icons.chat_rounded),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
          ],
          error: submitted && whatsappInvalid
              ? tr('رقم الواتساب مطلوب', 'Le numéro WhatsApp est requis')
              : null,
        ),
        AuthLabel(tr('كلمة المرور', 'Mot de passe'), top: 11),
        EpsPasswordField(
          controller: passwordController,
          height: 44,
          hint: tr('6 أحرف على الأقل', 'Au moins 6 caractères'),
          textInputAction: TextInputAction.next,
          errorText: submitted && passwordInvalid
              ? tr('كلمة المرور قصيرة', 'Mot de passe trop court')
              : null,
        ),
        AuthLabel(tr('تأكيد كلمة المرور', 'Confirmer le mot de passe'), top: 7),
        EpsPasswordField(
          controller: confirmPasswordController,
          height: 44,
          hint: tr('أعد كتابة كلمة المرور', 'Retape le mot de passe'),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => submit(),
          errorText: submitted && confirmInvalid
              ? tr(
                  'كلمتا المرور غير متطابقتين',
                  'Les deux mots de passe ne correspondent pas',
                )
              : null,
        ),
        // Optional: a friend's code gives them and you a reward later.
        if (widget.free) ...[
          AuthLabel(tr('الكلية', 'Faculté'), top: 7),
          DropdownButtonFormField<String>(
            initialValue: facultyName,
            decoration: InputDecoration(
              hintText: tr('اختر الكلية', 'Choisis la faculté'),
            ),
            items: [
              for (final f in faculties)
                DropdownMenuItem(value: f.name, child: Text(f.label)),
              DropdownMenuItem(
                value: tr('أخرى', 'Autre'),
                child: Text(tr('أخرى', 'Autre')),
              ),
            ],
            onChanged: (v) => setState(() => facultyName = v),
          ),
          AuthLabel(tr('القسم', 'Section'), top: 7),
          DropdownButtonFormField<String>(
            initialValue: courseId,
            decoration: InputDecoration(
              hintText: tr('اختر القسم', 'Choisis la section'),
            ),
            items: [
              for (final c in StoreScope.of(context).courses)
                DropdownMenuItem(value: c.id, child: Text(c.title)),
              DropdownMenuItem(
                value: 'other',
                child: Text(tr('أخرى', 'Autre')),
              ),
            ],
            onChanged: (v) => setState(() => courseId = v),
          ),
        ],
        // Optional: a friend's code gives them and you a reward later.
        AuthLabel(
          tr('كود الدعوة (اختياري)', 'Code d’invitation (facultatif)'),
          top: 7,
        ),
        AuthField(
          controller: referralController,
          height: 44,
          hint: tr('كود صديقك إن وُجد', 'Le code de ton ami, s’il en a un'),
          textInputAction: TextInputAction.done,
          leading: const Icon(Icons.card_giftcard_outlined),
        ),
        if (error != null) AuthErrorText(error!),
        EpsPrimaryButton(
          label: widget.free
              ? tr('إنشاء الحساب المجاني', 'Créer mon compte gratuit')
              : tr(
                  'التالي: اختيار القسم والمواد',
                  'Suivant : choix de la section et des matières',
                ),
          loading: sending,
          onPressed: submit,
        ),
      ],
    );
  }
}

/// The free-signup button on the login page (the card itself is removed).
class AuthFreeCard extends StatelessWidget {
  const AuthFreeCard({required this.onCreate, super.key});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return EpsPrimaryButton(
      label: tr('أنشئ حساباً مجانياً', 'Crée un compte gratuit'),
      icon: Icons.chevron_right_rounded,
      color: Eps.green,
      height: 39,
      radius: 11,
      fontSize: 9,
      onPressed: onCreate,
    );
  }
}

class SignupOtpScreen extends StatefulWidget {
  const SignupOtpScreen({
    required this.phone,
    required this.password,
    this.afterLogin,
    super.key,
  });

  final String phone;
  final String password;

  /// Paid signup: runs once the account is verified and signed in (sends the
  /// subscription request with the receipt).
  final Future<void> Function()? afterLogin;

  @override
  State<SignupOtpScreen> createState() => _SignupOtpScreenState();
}

class _SignupOtpScreenState extends State<SignupOtpScreen> {
  static const codeLength = 6;
  final code = TextEditingController();
  final focus = FocusNode();
  int seconds = 60;
  Timer? timer;
  bool sending = false;
  String? error;

  @override
  void initState() {
    super.initState();
    code.addListener(() => setState(() {}));
    startTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) => focus.requestFocus());
  }

  void startTimer() {
    timer?.cancel();
    seconds = 60;
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || seconds <= 1) {
        t.cancel();
        if (mounted) {
          setState(() => seconds = 0);
        }
        return;
      }
      setState(() => seconds--);
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    code.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> verify() async {
    if (code.text.length != codeLength) {
      setState(
        () => error = tr(
          'أدخل رمز التحقق المكون من $codeLength أرقام.',
          'Saisis le code de vérification à $codeLength chiffres.',
        ),
      );
      return;
    }
    final store = StoreScope.of(context);
    setState(() {
      sending = true;
      error = null;
    });
    try {
      final ok = await store.verifySignupAndLogin(
        phone: widget.phone,
        code: code.text,
        password: widget.password,
      );
      if (!mounted) {
        return;
      }
      if (ok) {
        final after = widget.afterLogin;
        if (after == null) {
          Navigator.of(context).popUntil((r) => r.isFirst);
          return;
        }
        final nav = Navigator.of(context);
        final messenger = ScaffoldMessenger.of(context);
        try {
          await after();
          nav.pushAndRemoveUntil(
            MaterialPageRoute(
              builder: (_) => const PaymentConfirmationScreen(),
            ),
            (r) => r.isFirst,
          );
        } on Object catch (e) {
          nav.popUntil((r) => r.isFirst);
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                tr(
                  'تم إنشاء حسابك، لكن تعذر إرسال الوصل: ${friendlyApiError(e)}. أعد إرساله من حسابي.',
                  'Ton compte est créé, mais le reçu n’a pas pu être envoyé : ${friendlyApiError(e)}. Renvoie-le depuis mon compte.',
                ),
              ),
            ),
          );
        }
      } else {
        setState(
          () => error =
              store.lastError ??
              tr('تعذر تسجيل الدخول.', 'Connexion impossible.'),
        );
      }
    } on Object catch (e) {
      setState(
        () => error = tr(
          'رمز التحقق غير صحيح. ${friendlyApiError(e)}',
          'Code de vérification incorrect. ${friendlyApiError(e)}',
        ),
      );
    } finally {
      if (mounted) {
        setState(() => sending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasError = error != null;
    return Scaffold(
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
                    child: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      color: Eps.blue,
                      size: 29,
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                Text(
                  tr('تحقق من رقمك', 'Vérifie ton numéro'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 23, color: Eps.ink, height: 1.5),
                ),
                const SizedBox(height: 3),
                Text(
                  tr(
                    'أرسلنا رمزاً من $codeLength أرقام إلى',
                    'Nous avons envoyé un code à $codeLength chiffres au',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 9, color: Eps.muted, height: 1.8),
                ),
                Text(
                  '+222 ${widget.phone}',
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: Eps.muted,
                  ),
                ),
                const SizedBox(height: 35),
                GestureDetector(
                  onTap: () => focus.requestFocus(),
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
                                        : i == code.text.length &&
                                              focus.hasFocus
                                        ? Eps.blue
                                        : const Color(0xFFDCE2EB),
                                  ),
                                ),
                                child: Text(
                                  i < code.text.length ? code.text[i] : '',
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
                            controller: code,
                            focusNode: focus,
                            keyboardType: TextInputType.number,
                            maxLength: codeLength,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            onSubmitted: (_) => verify(),
                            decoration: const InputDecoration(counterText: ''),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (error != null) AuthErrorText(error!),
                const SizedBox(height: 26),
                EpsPrimaryButton(
                  label: tr('تحقق من الرمز', 'Vérifier le code'),
                  loading: sending,
                  onPressed: verify,
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      tr('لم يصلك الرمز؟ ', 'Tu n’as pas reçu le code ? '),
                      style: TextStyle(fontSize: 9, color: Eps.muted),
                    ),
                    if (seconds > 0)
                      Text(
                        tr(
                          'إعادة الإرسال خلال 00:${seconds.toString().padLeft(2, '0')}',
                          'Renvoyer dans 00:${seconds.toString().padLeft(2, '0')}',
                        ),
                        style: const TextStyle(
                          fontSize: 9,
                          color: Color(0xFF8992A3),
                        ),
                      )
                    else
                      GestureDetector(
                        onTap: () async {
                          await StoreScope.of(
                            context,
                          ).resendSignupCode(widget.phone);
                          startTimer();
                        },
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
            ),
            Positioned(
              top: 17,
              left: 18,
              child: AuthBackButton(
                onTap: () => Navigator.of(context).maybePop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
