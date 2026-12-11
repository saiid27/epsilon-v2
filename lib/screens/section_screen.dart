part of '../main.dart';

/// What a student orders for a section package.
class SectionFeatureOrder {
  const SectionFeatureOrder({
    required this.courseId,
    required this.feature,
    required this.amount,
  });

  final String courseId;
  final String feature;
  final int amount;
}

/// One section: its two packages, and the groups of its subjects. A group
/// the student has not paid for is locked; tapping it opens its payment.
class SectionScreen extends StatelessWidget {
  const SectionScreen({required this.courseId, required this.title, super.key});

  final String courseId;
  final String title;

  @override
  Widget build(BuildContext context) {
    final learn = LearnScope.of(context);
    final section = learn.sectionById(courseId);
    final prices = section?.featurePrices ?? const <String, int>{};
    final subjects = learn.subjects
        .where((s) => s.courseId == courseId)
        .toList();
    final groups =
        [
          for (final g in learn.chatGroups)
            if (subjects.any((s) => s.id == g.subjectId)) g,
        ]..sort((a, b) {
          final ao = learn.canOpenGroup(a) ? 0 : 1;
          final bo = learn.canOpenGroup(b) ? 0 : 1;
          return ao.compareTo(bo);
        });
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: EpsilonAppBar(title: title, showLogout: false),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        children: [
          // Header: the choice of the plan, as in the design.
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('اختيار الخطة', 'Choix de la formule'),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF1B2A4E),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      section?.description.isNotEmpty == true
                          ? section!.description
                          : tr(
                              'اختر الخطة المناسبة لك للاستفادة من محتوى القسم',
                              'Choisis la formule qui te convient pour profiter du contenu de la section',
                            ),
                      style: const TextStyle(
                        fontSize: 11,
                        height: 1.6,
                        color: Color(0xFF6B7A90),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 16),
          _PlanTile(
            icon: Icons.groups_rounded,
            title: tr('المجموعات', 'Groupes'),
            subtitle: tr(
              'مجموعات الأساتذة والطلاب',
              'Groupes des enseignants et des étudiants',
            ),
            onTap: () => pushPage(
              context,
              SectionPackagePage(
                title: tr('المجموعات', 'Groupes'),
                child: _SectionPackageCard(
                  courseId: courseId,
                  sectionTitle: title,
                  feature: 'pkg_groups',
                  name: tr('المجموعات', 'Groupes'),
                  items: [
                    tr('PDF المواد', 'PDF des matières'),
                    tr(
                      'البث المباشر والحصص المجدولة',
                      'Diffusion en direct et séances programmées',
                    ),
                    tr(
                      'مجموعات المواد مع الأساتذة',
                      'Groupes des matières avec les enseignants',
                    ),
                  ],
                  icon: Icons.groups_rounded,
                  tint: const Color(0xFFDCE6FF),
                  price: prices['pkg_groups'] ?? 0,
                  extra: _GroupsList(groups: groups, subjects: subjects),
                  unlocked: groups.any(LearnScope.of(context).canOpenGroup),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _PlanTile(
            icon: Icons.play_arrow_rounded,
            title: tr('المحاضرات والدروس', 'Cours magistraux et leçons'),
            subtitle: tr(
              'اختر المواد التي تريد مشاهدة دروسها',
              'Choisis les matières dont tu veux voir les cours',
            ),
            // The subjects of the section, to choose from.
            onTap: () => pushPage(
              context,
              CatalogScreen(courseId: courseId, title: title),
            ),
          ),
        ],
      ),
    );
  }
}

/// One choice of the plan: a tinted icon, a title, a subtitle and an arrow.
class _PlanTile extends StatelessWidget {
  const _PlanTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: AlignmentDirectional.centerStart,
            end: AlignmentDirectional.centerEnd,
            colors: [Color(0xFF1747D6), Color(0xFF3B82F6)],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x401747D6),
              blurRadius: 18,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 66,
                  height: 66,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Icon(icon, color: Colors.white, size: 34),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xE6FFFFFF),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_left_rounded, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The details of one plan (what it includes, its price and the subscribe button).
class SectionPackagePage extends StatelessWidget {
  const SectionPackagePage({
    required this.title,
    required this.child,
    super.key,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEEF2FD),
      appBar: EpsilonAppBar(title: title, showLogout: false),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [child],
      ),
    );
  }
}

/// A section package: what it includes, its price, and its state.
class _SectionPackageCard extends StatelessWidget {
  const _SectionPackageCard({
    required this.courseId,
    required this.sectionTitle,
    required this.feature,
    required this.name,
    required this.items,
    required this.icon,
    required this.tint,
    required this.price,
    this.extra,
    this.unlocked = false,
  });

  /// The student already has access through this package's content (for
  /// groups: at least one group is open to them).
  final bool unlocked;

  final String courseId;
  final String sectionTitle;
  final String feature;
  final String name;
  final List<String> items;
  final IconData icon;
  final Color tint;
  final int price;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final learn = LearnScope.of(context);
    final active = learn.featureSubs
        .where(
          (f) => f.courseId == courseId && f.feature == feature && f.isActive,
        )
        .firstOrNull;
    final pending = learn.featureSubs
        .where(
          (f) => f.courseId == courseId && f.feature == feature && f.isPending,
        )
        .firstOrNull;
    final available = price > 0;

    final String status;
    final Color statusColor;
    if (active != null || unlocked) {
      status = tr('✓ مفعّلة', '✓ Activé');
      statusColor = Eps.green;
    } else if (!available) {
      status = tr(
        'لم تفعل بعد لهذا القسم',
        'Pas encore activé pour cette section',
      );
      statusColor = Eps.orangeInk;
    } else if (active != null) {
      status = tr('✓ مفعّلة', '✓ Activé');
      statusColor = Eps.green;
    } else if (pending != null) {
      status = tr('قيد المراجعة', 'En cours de vérification');
      statusColor = Eps.orangeInk;
    } else {
      status = tr(
        '${formatMru(price)} MRU / ${_per(feature)}',
        '${formatMru(price)} MRU / ${_perFr(feature)}',
      );
      statusColor = Eps.blue;
    }
    final showButton =
        available && active == null && !unlocked && pending == null;

    return Container(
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
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: Eps.blue, size: 21),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: Eps.ink,
                  ),
                ),
              ),
              Text(
                status,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: statusColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                children: [
                  Icon(
                    active != null
                        ? Icons.check_circle_rounded
                        : Icons.check_rounded,
                    size: 15,
                    color: Eps.green,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      item,
                      style: const TextStyle(fontSize: 11, color: Eps.ink),
                    ),
                  ),
                ],
              ),
            ),
          if (extra != null) ...[const SizedBox(height: 8), extra!],
          if (showButton) ...[
            const SizedBox(height: 10),
            EpsPrimaryButton(
              label: tr(
                'اشترك · ${formatMru(price)} MRU / ${_per(feature)}',
                'S’abonner · ${formatMru(price)} MRU / ${_perFr(feature)}',
              ),
              icon: Icons.shopping_bag_outlined,
              color: Eps.navy,
              onPressed: () => pushPage(
                context,
                SectionFeatureCheckoutScreen(
                  courseId: courseId,
                  sectionTitle: sectionTitle,
                  feature: feature,
                  name: name,
                  description: items.join(' · '),
                  price: price,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The section's groups: an open group opens, a locked one opens its payment.
class _GroupsList extends StatelessWidget {
  const _GroupsList({required this.groups, required this.subjects});

  final List<EpsChatGroup> groups;
  final List<EpsSubject> subjects;

  @override
  Widget build(BuildContext context) {
    final learn = LearnScope.of(context);
    if (groups.isEmpty) {
      return Text(
        tr(
          'لا توجد مجموعات في هذا القسم بعد.',
          'Aucun groupe dans cette section pour le moment.',
        ),
        style: TextStyle(fontSize: 10, color: Eps.muted),
      );
    }
    return Column(
      children: [
        for (final g in groups)
          Builder(
            builder: (context) {
              final subject = subjects
                  .where((s) => s.id == g.subjectId)
                  .firstOrNull;
              final open = learn.canOpenGroup(g);
              final name = g.name.isNotEmpty
                  ? g.name
                  : (subject?.displayName ?? tr('مجموعة', 'Groupe'));
              final String note;
              if (open) {
                note = tr('مفتوحة', 'Ouvert');
              } else if (g.price > 0) {
                note = tr(
                  '${formatMru(g.price)} MRU / شهر',
                  '${formatMru(g.price)} MRU / mois',
                );
              } else {
                note = tr('غير متاحة بعد', 'Pas encore disponible');
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    if (open) {
                      pushPage(
                        context,
                        GroupChatScreen(
                          group: g,
                          subjectName: subject?.displayName ?? '',
                        ),
                      );
                    } else if (g.price > 0) {
                      pushPage(context, GroupCheckoutScreen(group: g));
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: open ? Eps.greenSoft : const Color(0xFFF4F6FB),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          open
                              ? Icons.lock_open_rounded
                              : Icons.lock_outline_rounded,
                          size: 16,
                          color: open ? Eps.green : Eps.muted,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  color: Eps.ink,
                                ),
                              ),
                              Text(
                                subject?.displayName ?? '',
                                style: const TextStyle(
                                  fontSize: 9,
                                  color: Eps.blue,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          note,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: open ? Eps.green : Eps.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// Buying one feature of a section: its price, what it includes, and payment.
class SectionFeatureCheckoutScreen extends StatefulWidget {
  const SectionFeatureCheckoutScreen({
    required this.courseId,
    required this.sectionTitle,
    required this.feature,
    required this.name,
    required this.description,
    required this.price,
    super.key,
  });

  final String courseId;
  final String sectionTitle;
  final String feature;
  final String name;
  final String description;
  final int price;

  @override
  State<SectionFeatureCheckoutScreen> createState() =>
      _SectionFeatureCheckoutScreenState();
}

class _SectionFeatureCheckoutScreenState
    extends State<SectionFeatureCheckoutScreen> {
  String? methodId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final methods = store.paymentMethods;
    methodId ??= methods.firstOrNull?.id;
    final method = methods.where((m) => m.id == methodId).firstOrNull;

    return EpsPage(
      title: widget.name,
      bottom: EpsPrimaryButton(
        label: tr(
          'تم التحويل، رفع الوصل',
          'Virement effectué, envoyer le reçu',
        ),
        icon: Icons.upload_rounded,
        onPressed: method == null
            ? null
            : () => pushPage(
                context,
                ReceiptUploadScreen(
                  paymentMethodId: method.id,
                  featureOrder: SectionFeatureOrder(
                    courseId: widget.courseId,
                    feature: widget.feature,
                    amount: widget.price,
                  ),
                ),
              ),
      ),
      children: [
        Text(
          widget.sectionTitle,
          style: const TextStyle(fontSize: 11, color: Eps.muted),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Eps.blueSoft,
            borderRadius: BorderRadius.circular(Eps.radius),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.description,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Eps.ink,
                  ),
                ),
              ),
              Text(
                tr(
                  '${formatMru(widget.price)} MRU / ${_per(widget.feature)}',
                  '${formatMru(widget.price)} MRU / ${_perFr(widget.feature)}',
                ),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: Eps.blue,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          tr('طريقة الدفع', 'Mode de paiement'),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w900,
            color: Eps.ink,
          ),
        ),
        const SizedBox(height: 8),
        for (final m in methods)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: PaymentMethodTile(
              method: m,
              selected: m.id == methodId,
              onTap: () => setState(() => methodId = m.id),
            ),
          ),
      ],
    );
  }
}

/// The PDF files of every subject in a section, grouped by subject.
class SectionPdfsPage extends StatelessWidget {
  const SectionPdfsPage({
    required this.courseId,
    required this.sectionTitle,
    super.key,
  });

  final String courseId;
  final String sectionTitle;

  @override
  Widget build(BuildContext context) {
    final learn = LearnScope.of(context);
    final subjects = [
      for (final s in learn.subjects)
        if (s.courseId == courseId && learn.pdfsFor(s.id).isNotEmpty) s,
    ];
    return EpsPage(
      title: tr('ملفات PDF - $sectionTitle', 'Fichiers PDF - $sectionTitle'),
      children: [
        if (subjects.isEmpty)
          _EmptyNote(
            tr(
              'لا توجد ملفات PDF لمواد هذا القسم بعد',
              'Aucun fichier PDF pour les matières de cette section pour le moment',
            ),
          ),
        for (final subject in subjects) ...[
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 6),
            child: Text(
              subject.displayName,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: Eps.ink,
              ),
            ),
          ),
          for (final pdf in learn.pdfsFor(subject.id))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: PdfRow(pdf: pdf),
            ),
        ],
      ],
    );
  }
}

/// Videos are a yearly subscription, the other packages (groups) monthly.
bool _isYearlyFeature(String feature) =>
    feature == 'videos' || feature == 'pkg_videos';

String _per(String feature) => _isYearlyFeature(feature) ? 'سنة' : 'شهر';

String _perFr(String feature) => _isYearlyFeature(feature) ? 'an' : 'mois';
