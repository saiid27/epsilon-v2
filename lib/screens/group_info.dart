part of '../main.dart';

/// The group's info page: description, members, shared media and settings.
class GroupInfoScreen extends StatefulWidget {
  const GroupInfoScreen({
    required this.group,
    required this.subjectName,
    required this.messages,
    required this.isStaff,
    super.key,
  });

  final EpsChatGroup group;
  final String subjectName;
  final List<EpsChatMessage> messages;
  final bool isStaff;

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  late EpsChatGroup group = widget.group;
  List<({String id, String name, String photo, String username})> members = [];
  Set<String> online = {};
  Map<String, EpsStudentInfo> teacherInfos = {};
  bool loading = true;
  bool searching = false;
  String messageQuery = '';
  String memberQuery = '';
  final messageSearch = TextEditingController();
  final memberSearch = TextEditingController();

  LearnStore get learn => LearnScope.read(context);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => loadMembers());
  }

  @override
  void dispose() {
    messageSearch.dispose();
    memberSearch.dispose();
    super.dispose();
  }

  Future<void> loadMembers() async {
    try {
      members = await learn.repo.groupMembers(group.id, group.subjectId);
      online = await learn.repo.onlineUserIds(group.id);
      final ids = teacherIdsOf(group);
      if (ids.isNotEmpty) {
        teacherInfos = await learn.repo.studentInfo(ids);
      }
    } on Object {
      members = [];
    }
    if (mounted) setState(() => loading = false);
  }

  /// The subject's teacher, then the teachers the admin linked to the group.
  List<String> teacherIdsOf(EpsChatGroup g) => {
    if ((learn.subjectById(g.subjectId)?.teacherId ?? '').isNotEmpty)
      learn.subjectById(g.subjectId)!.teacherId!,
    ...g.teacherIds,
  }.toList();

  Future<void> refreshGroup() async {
    try {
      final g = await learn.repo.chatGroupById(group.id);
      if (mounted) setState(() => group = g);
    } on Object {
      // Keep the last known values.
    }
  }

  Future<void> editText({
    required String title,
    required String initial,
    required Future<void> Function(String value) save,
    int maxLines = 1,
  }) async {
    final controller = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          maxLines: maxLines,
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr('إلغاء', 'Annuler')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr('حفظ', 'Enregistrer')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await save(controller.text);
      await refreshGroup();
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyApiError(e))));
      }
    }
  }

  Future<void> toggleLocked() async {
    final user = StoreScope.of(context).currentUser;
    await learn.repo.setChatLockedAnnounced(
      groupId: group.id,
      senderId: user?.id ?? '',
      senderName: user?.name ?? '',
      locked: !group.locked,
    );
    await refreshGroup();
  }

  Future<void> toggleHidden() async {
    await learn.repo.setChatGroupActive(group.id, !group.active);
    await refreshGroup();
  }

  void shareGroup() {
    final text = group.description.isEmpty
        ? group.name
        : '${group.name}\n${group.description}';
    share.SharePlus.instance.share(share.ShareParams(text: text));
  }

  @override
  Widget build(BuildContext context) {
    final teachers = [
      for (final id in teacherIdsOf(group))
        if (learn.teachers.where((t) => t.id == id).firstOrNull case final t?)
          (id: t.id, name: t.name),
    ];
    final media = widget.messages;
    final images = media.where((m) => m.imageUrl.isNotEmpty).toList();
    final files = media.where((m) => m.fileUrl.isNotEmpty).toList();
    final voices = media.where((m) => m.audioUrl.isNotEmpty).toList();
    final videos = media.where((m) => m.videoUrl.isNotEmpty).toList();
    final title = group.name.isNotEmpty ? group.name : widget.subjectName;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: _wall,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Container(
                color: _bar,
                padding: const EdgeInsets.fromLTRB(4, 6, 8, 8),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        color: Colors.white,
                      ),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const Spacer(),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Center(
                child: _GroupLogo(name: title, color: _accent),
              ),
              const SizedBox(height: 12),
              Center(
                child: Text(
                  title,
                  style: TextStyle(
                    color: chatLook.value.text,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Center(
                child: Text(
                  group.active
                      ? widget.subjectName
                      : tr('المجموعة مخفية', 'Groupe masqué'),
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
              ),
              const SizedBox(height: 14),
              if (group.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Text(
                    group.description,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: chatLook.value.text, height: 1.5),
                  ),
                )
              else if (widget.isStaff)
                Center(
                  child: TextButton(
                    onPressed: () => editText(
                      title: tr('وصف المجموعة', 'Description du groupe'),
                      initial: '',
                      maxLines: 3,
                      save: (v) =>
                          learn.repo.updateChatGroup(group.id, description: v),
                    ),
                    child: Text(
                      tr(
                        'إضافة وصف للمجموعة',
                        'Ajouter une description au groupe',
                      ),
                      style: TextStyle(
                        color: _accent,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _ActionCircle(
                    icon: Icons.search_rounded,
                    label: tr('بحث', 'Rechercher'),
                    onTap: () => setState(() => searching = !searching),
                  ),
                  _ActionCircle(
                    icon: Icons.share_rounded,
                    label: tr('مشاركة', 'Partager'),
                    onTap: shareGroup,
                  ),
                  if (widget.isStaff)
                    _ActionCircle(
                      icon: Icons.edit_rounded,
                      label: tr('تعديل الاسم', 'Modifier le nom'),
                      onTap: () => editText(
                        title: tr('اسم المجموعة', 'Nom du groupe'),
                        initial: group.name,
                        save: (v) =>
                            learn.repo.updateChatGroup(group.id, name: v),
                      ),
                    ),
                ],
              ),
              if (searching) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    controller: messageSearch,
                    onChanged: (v) => setState(() => messageQuery = v.trim()),
                    decoration: InputDecoration(
                      hintText: tr(
                        'ابحث في الرسائل',
                        'Rechercher dans les messages',
                      ),
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                ),
                if (messageQuery.isNotEmpty)
                  for (final m
                      in media
                          .where((m) => m.body.contains(messageQuery))
                          .take(30))
                    ListTile(
                      dense: true,
                      title: Text(
                        m.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: chatLook.value.text),
                      ),
                      subtitle: Text(
                        m.senderName,
                        style: TextStyle(color: _muted, fontSize: 11),
                      ),
                    ),
              ],
              SizedBox(height: 16),
              TabBar(
                labelColor: _accent,
                unselectedLabelColor: _muted,
                indicatorColor: _accent,
                tabs: [
                  Tab(text: tr('الأعضاء', 'Membres')),
                  Tab(text: tr('الوسائط', 'Médias')),
                  Tab(text: tr('الإعدادات', 'Paramètres')),
                ],
              ),
              SizedBox(
                height: 460,
                child: TabBarView(
                  children: [
                    _membersTab(teachers),
                    _mediaTab(images, files, voices, videos),
                    _settingsTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _membersTab(List<({String id, String name})> teachers) {
    final q = memberQuery.trim();
    final teacherIds = {for (final t in teachers) t.id};
    final list = members
        .where(
          (m) =>
              !teacherIds.contains(m.id) && (q.isEmpty || m.name.contains(q)),
        )
        .toList();
    final shownTeachers = [
      for (final t in teachers)
        if (t.name.isNotEmpty && (q.isEmpty || t.name.contains(q))) t,
    ];
    final showTeacher = shownTeachers.isNotEmpty;
    final total = list.length + teachers.length;
    final onlineCount =
        list.where((m) => online.contains(m.id)).length +
        teachers.where((t) => online.contains(t.id)).length;
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: TextField(
            controller: memberSearch,
            onChanged: (v) => setState(() => memberQuery = v),
            decoration: InputDecoration(
              hintText: tr(
                '$total عضوًا - ابحث',
                '$total membre(s) - Rechercher',
              ),
              prefixIcon: const Icon(Icons.search_rounded),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            tr(
              'المتصلون الآن: $onlineCount من $total',
              'En ligne maintenant : $onlineCount sur $total',
            ),
            style: const TextStyle(
              color: Color(0xFF16A36A),
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
        ),
        if (loading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          ),
        for (final t in shownTeachers)
          ListTile(
            leading: _OnlineAvatar(
              name: t.name,
              photo: teacherInfos[t.id]?.photo ?? '',
              online: online.contains(t.id),
            ),
            title: Text(t.name, style: TextStyle(color: chatLook.value.text)),
            subtitle: _usernameText(teacherInfos[t.id]?.username ?? ''),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFDCF8C6),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                tr('مشرف المجموعة', 'Administrateur du groupe'),
                style: TextStyle(fontSize: 11, color: Color(0xFF1B5E20)),
              ),
            ),
          ),
        for (final m in list)
          ListTile(
            leading: _OnlineAvatar(
              name: m.name,
              photo: m.photo,
              online: online.contains(m.id),
            ),
            title: Text(m.name, style: TextStyle(color: chatLook.value.text)),
            subtitle: _usernameText(m.username),
          ),
        if (!loading && list.isEmpty && !showTeacher)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              tr('لا يوجد أعضاء بعد.', 'Aucun membre pour le moment.'),
              style: TextStyle(color: _muted),
            ),
          ),
      ],
    );
  }

  Widget _mediaTab(
    List<EpsChatMessage> images,
    List<EpsChatMessage> files,
    List<EpsChatMessage> voices,
    List<EpsChatMessage> videos,
  ) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(
          tr('الفيديوهات (${videos.length})', 'Vidéos (${videos.length})'),
          style: TextStyle(color: _muted, fontWeight: FontWeight.w800),
        ),
        for (final m in videos)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundColor: _accent,
              child: const Icon(Icons.play_arrow_rounded, color: Colors.white),
            ),
            title: Text(
              m.body.isNotEmpty ? m.body : tr('فيديو', 'Vidéo'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: chatLook.value.text),
            ),
            subtitle: Text(
              m.senderName,
              style: TextStyle(color: _muted, fontSize: 11),
            ),
            onTap: () => showDialog<void>(
              context: context,
              builder: (c) => _VideoDialog(url: m.videoUrl),
            ),
          ),
        const SizedBox(height: 16),
        Text(
          tr('الصور (${images.length})', 'Photos (${images.length})'),
          style: TextStyle(color: _muted, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final m in images)
              GestureDetector(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    fullscreenDialog: true,
                    builder: (_) => Scaffold(
                      backgroundColor: Colors.black,
                      appBar: AppBar(
                        backgroundColor: Colors.black,
                        foregroundColor: Colors.white,
                      ),
                      body: Center(
                        child: InteractiveViewer(
                          child: Image.network(m.imageUrl, fit: BoxFit.contain),
                        ),
                      ),
                    ),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    m.imageUrl,
                    width: 96,
                    height: 96,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          tr('الملفات (${files.length})', 'Fichiers (${files.length})'),
          style: TextStyle(color: _muted, fontWeight: FontWeight.w800),
        ),
        for (final m in files)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.insert_drive_file_rounded, color: _accent),
            title: Text(
              m.fileName.isNotEmpty ? m.fileName : tr('ملف', 'Fichier'),
              style: TextStyle(color: chatLook.value.text),
            ),
            onTap: () => launchUrl(
              Uri.parse(m.fileUrl),
              mode: LaunchMode.externalApplication,
            ),
          ),
        const SizedBox(height: 16),
        Text(
          tr(
            'التسجيلات الصوتية (${voices.length})',
            'Messages vocaux (${voices.length})',
          ),
          style: TextStyle(color: _muted, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }

  Widget _settingsTab() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.payments_rounded, color: _accent),
          title: Text(
            tr('سعر الاشتراك', 'Prix de l’abonnement'),
            style: TextStyle(color: chatLook.value.text),
          ),
          trailing: Text(
            tr('MRU ${group.price} / شهر', 'MRU ${group.price} / mois'),
            style: TextStyle(color: _muted),
          ),
        ),
        if (widget.isStaff) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: _accent,
            title: Text(
              tr('قفل المجموعة', 'Fermer le groupe'),
              style: TextStyle(color: chatLook.value.text),
            ),
            subtitle: Text(
              tr('يمنع الطلاب من الكتابة', 'Empêche les étudiants d’écrire'),
              style: TextStyle(color: _muted, fontSize: 11),
            ),
            value: group.locked,
            onChanged: (_) => toggleLocked(),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: _accent,
            title: Text(
              tr('إظهار المجموعة للطلاب', 'Afficher le groupe aux étudiants'),
              style: TextStyle(color: chatLook.value.text),
            ),
            subtitle: Text(
              tr(
                'عند الإيقاف تختفي عن الطلاب',
                'Lorsque c’est désactivé, le groupe disparaît pour les étudiants',
              ),
              style: TextStyle(color: _muted, fontSize: 11),
            ),
            value: group.active,
            onChanged: (_) => toggleHidden(),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.notes_rounded, color: _accent),
            title: Text(
              tr('تعديل وصف المجموعة', 'Modifier la description du groupe'),
              style: TextStyle(color: chatLook.value.text),
            ),
            onTap: () => editText(
              title: tr('وصف المجموعة', 'Description du groupe'),
              initial: group.description,
              maxLines: 3,
              save: (v) => learn.repo.updateChatGroup(group.id, description: v),
            ),
          ),
        ],
      ],
    );
  }
}

class _ActionCircle extends StatelessWidget {
  const _ActionCircle({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: chatLook.value.incoming,
            child: Icon(icon, color: chatLook.value.text),
          ),
          const SizedBox(height: 6),
          Text(label, style: TextStyle(color: _muted, fontSize: 12)),
        ],
      ),
    );
  }
}

/// The name the student chose, shown under the name (for example @ahmed).
Widget? _usernameText(String username) {
  if (username.isEmpty) return null;
  return Text('@$username', style: TextStyle(color: _muted, fontSize: 11));
}

/// An avatar with a green dot when the person is in the group now.
class _OnlineAvatar extends StatelessWidget {
  const _OnlineAvatar({
    required this.name,
    required this.photo,
    required this.online,
  });

  final String name;
  final String photo;
  final bool online;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        _Avatar(name: name, photo: photo, radius: 20),
        if (online)
          PositionedDirectional(
            bottom: 0,
            end: 0,
            child: Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                color: const Color(0xFF16A36A),
                shape: BoxShape.circle,
                border: Border.all(color: _bar, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}
