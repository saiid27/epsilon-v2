part of '../main.dart';

/// Unified payment requests with tabs for different types: groups, videos, assistant, etc.
class AdminPaymentRequests extends StatefulWidget {
  const AdminPaymentRequests({this.only, super.key});

  /// 'groups': only the group payments, as a page of its own.
  /// 'features': only the section packages and videos, inline in a list.
  /// null: every kind, in tabs.
  final String? only;

  @override
  State<AdminPaymentRequests> createState() => _AdminPaymentRequestsState();
}

class _AdminPaymentRequestsState extends State<AdminPaymentRequests>
    with TickerProviderStateMixin {
  late final _tabController = TabController(length: 4, vsync: this);

  List<EpsGroupSub> groupSubs = [];
  List<EpsSectionFeatureSub> featureSubs = [];
  Map<String, EpsStudentInfo> people = {};
  bool loading = true;
  String error = '';

  static const _featureNames = {
    'pkg_groups': 'باقة المجموعات',
    'pkg_videos': 'باقة الاشتراك',
    'videos': 'الفيديوهات المسجلة',
    'live': 'البث المباشر',
    'assistant': 'مساعد Epsilon AI',
  };

  static const _featureIncludes = {
    'pkg_groups': 'PDF المواد، البث المباشر والحصص، المجموعات',
    'pkg_videos': 'الفيديوهات المسجلة، PDF المواد',
    'videos': 'الفيديوهات المسجلة',
    'live': 'البث المباشر',
    'assistant': 'مساعد Epsilon AI',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final learn = LearnScope.read(context);
    setState(() => loading = true);
    try {
      final results = await Future.wait<List<dynamic>>([
        learn.repo.groupSubscriptions(),
        learn.repo.sectionFeatureSubscriptions(),
      ]);

      final groups = results[0].cast<EpsGroupSub>();
      final features = results[1].cast<EpsSectionFeatureSub>();

      final allStudentIds = <String>{
        for (final g in groups) g.studentId,
        for (final f in features) f.studentId,
      };

      final who = await learn.repo.studentInfo(allStudentIds.toList());

      if (mounted) {
        setState(() {
          groupSubs = groups;
          featureSubs = features;
          people = who;
          loading = false;
          error = '';
        });
      }
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = friendlyApiError(e);
        });
      }
    }
  }

  Future<void> _reviewGroup(EpsGroupSub sub, bool approve) async {
    final learn = LearnScope.read(context);
    try {
      await learn.repo.reviewGroupSubscription(
        sub: sub,
        approve: approve,
        reason: approve ? '' : 'لم يتم التحقق من الدفع',
      );
      await _load();
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyApiError(e))));
      }
    }
  }

  Future<void> _reviewFeature(EpsSectionFeatureSub sub, bool approve) async {
    final learn = LearnScope.read(context);
    try {
      await learn.repo.reviewSectionFeature(
        sub: sub,
        approve: approve,
        reason: approve ? '' : 'لم يتم التحقق من الدفع',
      );
      await _load();
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyApiError(e))));
      }
    }
  }

  void _showReceipt(String data) {
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        content: data.startsWith('data:')
            ? Image.memory(base64Decode(data.split(',').last))
            : data.startsWith('http')
            ? Image.network(data)
            : Text(data.isEmpty ? 'لا يوجد وصل' : data),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final learn = LearnScope.of(context);

    final groupsPending = groupSubs.where((s) => s.isPending).toList();
    final groupsDone = groupSubs.where((s) => !s.isPending).toList();

    final videoPending = featureSubs
        .where((s) => s.isPending && s.feature == 'videos')
        .toList();
    final videoDone = featureSubs
        .where((s) => !s.isPending && s.feature == 'videos')
        .toList();

    final assistantPending = featureSubs
        .where((s) => s.isPending && s.feature == 'assistant')
        .toList();
    final assistantDone = featureSubs
        .where((s) => !s.isPending && s.feature == 'assistant')
        .toList();

    final otherPending = featureSubs
        .where(
          (s) =>
              s.isPending && s.feature != 'videos' && s.feature != 'assistant',
        )
        .toList();
    final otherDone = featureSubs
        .where(
          (s) =>
              !s.isPending && s.feature != 'videos' && s.feature != 'assistant',
        )
        .toList();

    if (widget.only == 'groups' || widget.only == 'features') {
      final inline = widget.only == 'features';
      if (loading) {
        return const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (error.isNotEmpty) {
        return Padding(
          padding: const EdgeInsets.all(18),
          child: Text(
            error,
            style: const TextStyle(color: Eps.red, fontSize: 10),
          ),
        );
      }
      String groupTitle(Object item) {
        final g = item as EpsGroupSub;
        final group = learn.chatGroups
            .where((x) => x.id == g.groupId)
            .firstOrNull;
        if (group == null) return 'مجموعة';
        return group.name.isNotEmpty
            ? group.name
            : (learn.subjectById(group.subjectId)?.displayName ?? 'مجموعة');
      }

      String featureTitle(Object item) {
        final f = item as EpsSectionFeatureSub;
        final course = learn.sectionById(f.courseId)?.title ?? 'قسم';
        return '${_featureNames[f.feature] ?? f.feature} · $course';
      }

      final tab = inline
          ? _PaymentTab<EpsSectionFeatureSub>(
              inline: true,
              pending: featureSubs.where((s) => s.isPending).toList(),
              done: featureSubs.where((s) => !s.isPending).toList(),
              people: people,
              onReview: _reviewFeature,
              onShowReceipt: _showReceipt,
              buildTitle: featureTitle,
              buildSubtitle: (f) =>
                  'يشمل: ${_featureIncludes[f.feature] ?? ''}',
            )
          : _PaymentTab<EpsGroupSub>(
              pending: groupsPending,
              done: groupsDone,
              people: people,
              onReview: _reviewGroup,
              onShowReceipt: _showReceipt,
              buildTitle: groupTitle,
              buildSubtitle: (_) =>
                  'نوع الاشتراك: مجموعة · يشمل: محادثة المجموعة، الصور والصوت والاستطلاعات',
            );
      if (inline) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 18, 12, 0),
              child: Text(
                'باقات الأقسام والفيديوهات المسجلة',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
              ),
            ),
            tab,
          ],
        );
      }
      return Scaffold(
        backgroundColor: Eps.bg,
        body: RefreshIndicator(onRefresh: _load, child: tab),
      );
    }

    // The tabs need a bounded height, so this page is not a scrolling
    // EpsPage: inside a list the tab contents never laid out and only the
    // counts in the tab titles showed.
    final Widget body;
    if (loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (error.isNotEmpty) {
      body = Padding(
        padding: const EdgeInsets.all(18),
        child: Text(
          error,
          style: const TextStyle(color: Eps.red, fontSize: 10),
        ),
      );
    } else {
      body = Column(
        children: [
          Theme(
            data: Theme.of(context).copyWith(
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
            ),
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabs: [
                Tab(text: 'دفع المجموعات (${groupsPending.length})'),
                Tab(text: 'دفع الفيديوهات (${videoPending.length})'),
                Tab(text: 'دفع مساعد Epsilon (${assistantPending.length})'),
                Tab(text: 'طلبات أخرى (${otherPending.length})'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // Groups Tab
                _PaymentTab(
                  pending: groupsPending,
                  done: groupsDone,
                  people: people,
                  onReview: _reviewGroup,
                  onShowReceipt: _showReceipt,
                  buildTitle: (item) {
                    final g = item as EpsGroupSub;
                    final group = learn.chatGroups
                        .where((x) => x.id == g.groupId)
                        .firstOrNull;
                    if (group == null) return 'مجموعة';
                    return group.name.isNotEmpty
                        ? group.name
                        : (learn.subjectById(group.subjectId)?.displayName ??
                              'مجموعة');
                  },
                  buildSubtitle: (item) {
                    final g = item as EpsGroupSub;
                    return 'نوع الاشتراك: مجموعة · يشمل: محادثة المجموعة، الصور والصوت والاستطلاعات';
                  },
                ),
                // Videos Tab
                _PaymentTab(
                  pending: videoPending,
                  done: videoDone,
                  people: people,
                  onReview: _reviewFeature,
                  onShowReceipt: _showReceipt,
                  buildTitle: (item) {
                    final f = item as EpsSectionFeatureSub;
                    final course =
                        learn.sectionById(f.courseId)?.title ?? 'قسم';
                    return '${_featureNames[f.feature] ?? f.feature} · $course';
                  },
                  buildSubtitle: (item) {
                    final f = item as EpsSectionFeatureSub;
                    return 'يشمل: ${_featureIncludes[f.feature] ?? ''}';
                  },
                ),
                // Assistant Tab
                _PaymentTab(
                  pending: assistantPending,
                  done: assistantDone,
                  people: people,
                  onReview: _reviewFeature,
                  onShowReceipt: _showReceipt,
                  buildTitle: (item) {
                    final f = item as EpsSectionFeatureSub;
                    final course =
                        learn.sectionById(f.courseId)?.title ?? 'قسم';
                    return '${_featureNames[f.feature] ?? f.feature} · $course';
                  },
                  buildSubtitle: (item) {
                    final f = item as EpsSectionFeatureSub;
                    return 'يشمل: ${_featureIncludes[f.feature] ?? ''}';
                  },
                ),
                // Other Tab
                _PaymentTab(
                  pending: otherPending,
                  done: otherDone,
                  people: people,
                  onReview: _reviewFeature,
                  onShowReceipt: _showReceipt,
                  buildTitle: (item) {
                    final f = item as EpsSectionFeatureSub;
                    final course =
                        learn.sectionById(f.courseId)?.title ?? 'قسم';
                    return '${_featureNames[f.feature] ?? f.feature} · $course';
                  },
                  buildSubtitle: (item) {
                    final f = item as EpsSectionFeatureSub;
                    return 'يشمل: ${_featureIncludes[f.feature] ?? ''}';
                  },
                ),
              ],
            ),
          ),
        ],
      );
    }
    return Scaffold(
      backgroundColor: Eps.bg,
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18),
              child: EpsPageHeader(title: 'طلبات الدفع'),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

/// A tab showing pending and completed payment requests.
class _PaymentTab<T> extends StatelessWidget {
  const _PaymentTab({
    this.inline = false,
    required this.pending,
    required this.done,
    required this.people,
    required this.onReview,
    required this.onShowReceipt,
    required this.buildTitle,
    required this.buildSubtitle,
  });

  /// Inside another list: no scrolling of its own.
  final bool inline;
  final List<T> pending;
  final List<T> done;
  final Map<String, EpsStudentInfo> people;
  final Function(T, bool) onReview;
  final Function(String) onShowReceipt;
  final String Function(T) buildTitle;
  final String Function(T) buildSubtitle;

  String _getAmount(T item) {
    if (item is EpsGroupSub) {
      return formatMru((item as EpsGroupSub).amount);
    } else {
      return formatMru((item as EpsSectionFeatureSub).amount);
    }
  }

  String _getRef(T item) {
    if (item is EpsGroupSub) {
      return (item as EpsGroupSub).ref;
    } else {
      return (item as EpsSectionFeatureSub).ref;
    }
  }

  String _getStudentId(T item) {
    if (item is EpsGroupSub) {
      return (item as EpsGroupSub).studentId;
    } else {
      return (item as EpsSectionFeatureSub).studentId;
    }
  }

  DateTime _getCreatedAt(T item) {
    if (item is EpsGroupSub) {
      return (item as EpsGroupSub).createdAt;
    } else {
      return (item as EpsSectionFeatureSub).createdAt;
    }
  }

  String _getReceiptUrl(T item) {
    if (item is EpsGroupSub) {
      return (item as EpsGroupSub).receiptUrl;
    } else {
      return (item as EpsSectionFeatureSub).receiptUrl;
    }
  }

  String _getStatus(T item) {
    if (item is EpsGroupSub) {
      final g = item as EpsGroupSub;
      return g.isActive
          ? 'مفعّلة'
          : g.rawStatus == SubscriptionStatus.rejected
          ? 'مرفوضة'
          : 'منتهية';
    } else {
      final f = item as EpsSectionFeatureSub;
      return f.isActive
          ? 'مفعّلة'
          : f.status == 'rejected'
          ? 'مرفوضة'
          : 'منتهية';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      shrinkWrap: inline,
      physics: inline ? const NeverScrollableScrollPhysics() : null,
      padding: const EdgeInsets.all(0),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            'بانتظار المراجعة (${pending.length})',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
          ),
        ),
        if (pending.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: const Text(
              'لا توجد طلبات جديدة.',
              style: TextStyle(fontSize: 10, color: Eps.muted),
            ),
          ),
        for (final item in pending)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(Eps.radius),
              boxShadow: Eps.cardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  buildTitle(item),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  buildSubtitle(item),
                  style: const TextStyle(fontSize: 10, color: Eps.blue),
                ),
                const SizedBox(height: 8),
                Text(
                  'وقت الطلب: ${formatRequestDateTime(_getCreatedAt(item))}',
                  style: const TextStyle(fontSize: 10, color: Eps.muted),
                ),
                StudentLine(info: people[_getStudentId(item)]),
                const SizedBox(height: 4),
                Text(
                  '${_getAmount(item)} · ${_getRef(item)}',
                  style: const TextStyle(fontSize: 10, color: Eps.muted),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => onShowReceipt(_getReceiptUrl(item)),
                      child: const Text('عرض الوصل'),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => onReview(item, false),
                      child: const Text(
                        'رفض',
                        style: TextStyle(color: Eps.red),
                      ),
                    ),
                    FilledButton(
                      onPressed: () => onReview(item, true),
                      child: const Text('قبول'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: const Text(
            'السابقة',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(height: 6),
        for (final item in done)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            child: Text(
              '${buildTitle(item)} · ${people[_getStudentId(item)]?.name ?? 'طالب'} · ${_getStatus(item)}',
              style: const TextStyle(fontSize: 10, color: Eps.muted),
            ),
          ),
        const SizedBox(height: 20),
      ],
    );
  }
}
