part of '../main.dart';

const _reactionEmojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

/// Generate a short ID for a user (e.g., "ST#A2F5")
String _generateShortUserId(String userId) {
  final hex = userId.hashCode.abs().toRadixString(16).toUpperCase();
  return 'ST#${hex.padLeft(4, '0').substring(0, 4)}';
}

/// The chat group of one subject, like a WhatsApp group. The teacher posts
/// text and images, and can lock the group; students ask while it is open.
/// The chat screen: applies the chosen look (colours and font) to everything in it.
class GroupChatScreen extends StatelessWidget {
  const GroupChatScreen({
    required this.group,
    required this.subjectName,
    super.key,
  });

  final EpsChatGroup group;
  final String subjectName;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ChatLook>(
      valueListenable: chatLook,
      builder: (context, look, _) => DefaultTextStyle(
        style: look.textStyle,
        child: _GroupChatBody(group: group, subjectName: subjectName),
      ),
    );
  }
}

class _GroupChatBody extends StatefulWidget {
  const _GroupChatBody({required this.group, required this.subjectName});

  final EpsChatGroup group;
  final String subjectName;

  @override
  State<_GroupChatBody> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<_GroupChatBody> {
  // The group's own name (the admin or the teacher gave it), else the subject's.
  String get _title =>
      widget.group.name.isNotEmpty ? widget.group.name : widget.subjectName;

  final input = TextEditingController();
  final scroll = ScrollController();
  EpsChatGroup? group;
  List<EpsChatMessage> messages = [];
  // message id -> the reactions on it
  Map<String, List<EpsChatReaction>> reactions = {};
  final recorder = AudioRecorder();
  final player = AudioPlayer();
  // The voice note playing now, and the ones the student has opened.
  String? playingVoice;
  final openedVoices = <String>{};
  StreamSubscription<PlayerState>? playerSub;
  bool recording = false;
  // sender id -> name and photo, for the avatars in the chat
  Map<String, ({String name, String photo})> people = {};
  // poll message id -> the votes on it
  Map<String, List<({String userId, int option})>> pollVotes = {};
  EpsChatMessage? replyingTo;
  bool loading = true;
  bool sending = false;
  // A video being uploaded: it shows in the chat with its progress.
  _PendingVideo? pendingVideo;
  // The staff writes the next message as the lesson topic.
  bool topicMode = false;
  String error = '';
  Timer? poll;
  Timer? presence;
  int online = 0;

  @override
  void initState() {
    super.initState();
    scroll.addListener(() {
      // Near the top: load the older messages.
      if (scroll.hasClients && scroll.position.pixels < 240) {
        loadOlder();
      }
    });
    playerSub = player.onPlayerStateChanged.listen((st) {
      if (!mounted) return;
      if (st == PlayerState.completed || st == PlayerState.stopped) {
        setState(() => playingVoice = null);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await load();
      // New messages arrive every few seconds without leaving the screen.
      poll = Timer.periodic(Duration(seconds: 4), (_) => refresh());
      // Presence: this user is shown in the group, and the count of people is kept fresh.
      presence = Timer.periodic(Duration(minutes: 1), (_) => beat());
      beat();
    });
  }

  Future<void> beat() async {
    final g0 = group;
    final user = me;
    if (g0 == null || user == null || !mounted) return;
    try {
      await repo.touchPresence(g0.id, user.id);
      final n = await repo.onlineCount(g0.id);
      if (mounted) setState(() => online = n);
    } on Object {
      // Presence is a convenience; a missed beat is retried next minute.
    }
  }

  @override
  void dispose() {
    playerSub?.cancel();
    presence?.cancel();
    poll?.cancel();
    recorder.dispose();
    player.dispose();
    sendPlayer.dispose();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  LearnRepository get repo => LearnScope.read(context).repo;

  AppUser? get me => StoreScope.of(context).currentUser;

  bool get isStaff =>
      me?.role == UserRole.teacher || me?.role == UserRole.admin;

  /// Pins a message at the top of the group, or unpins it when it is already pinned.
  Future<void> pinMessage(EpsChatMessage m) async {
    final g0 = group;
    if (g0 == null) return;
    final unpin = g0.pinnedId == m.id;
    try {
      await repo.setPinnedMessage(g0.id, unpin ? null : m.id);
      await load();
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    }
  }

  /// The pinned message bar: tap to read the message in full.
  Widget pinnedBar() {
    final id = group?.pinnedId;
    if (id == null) return const SizedBox.shrink();
    final m = messages.where((x) => x.id == id).firstOrNull;
    if (m == null) return const SizedBox.shrink();
    final preview = m.body.isNotEmpty
        ? m.body
        : (m.imageUrl.isNotEmpty
              ? tr(tr('صورة', 'Photo'), 'Photo')
              : (m.videoUrl.isNotEmpty
                    ? tr(tr('فيديو', 'Vidéo'), 'Vidéo')
                    : tr(tr('رسالة صوتية', 'Message vocal'), 'Message vocal')));
    return GestureDetector(
      onTap: () => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('${m.senderName} (${_generateShortUserId(m.senderId)})'),
          content: Text(m.body.isNotEmpty ? m.body : preview),
        ),
      ),
      child: Container(
        margin: const EdgeInsets.fromLTRB(10, 4, 10, 4),
        padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
        decoration: BoxDecoration(
          color: _bar,
          borderRadius: BorderRadius.circular(10),
          border: Border(left: BorderSide(color: _accent, width: 4)),
        ),
        child: Row(
          children: [
            Icon(Icons.push_pin_rounded, size: 16, color: _accent),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr(
                      tr(
                        'رسالة مثبتة • ${m.senderName} (${_generateShortUserId(m.senderId)})',
                        'Message épinglé • ${m.senderName} (${_generateShortUserId(m.senderId)})',
                      ),
                      'Message épinglé • ${m.senderName} (${_generateShortUserId(m.senderId)})',
                    ),
                    style: TextStyle(
                      fontSize: 11,
                      color: _accent,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: _muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The attachment sheet: colour icon tiles in rows of four, then the
  /// recent photos and videos from the phone's gallery.
  void pickAttachment() {
    final options = <_AttachOption>[
      // TODO: Fix flutter_contacts bug - disabled temporarily
      // _AttachOption(
      //   icon: Icons.contacts_rounded,
      //   color: Color(0xFF1769FF),
      //   label: tr('جهة اتصال', 'Contact'),
      //   onTap: shareContact,
      // ),
      _AttachOption(
        icon: Icons.location_on_rounded,
        color: Color(0xFF16A34A),
        label: tr('الموقع', 'Position'),
        onTap: shareLocation,
      ),
      _AttachOption(
        icon: Icons.photo_camera_rounded,
        color: Color(0xFFE11D48),
        label: tr('الكاميرا', 'Caméra'),
        onTap: takePhoto,
      ),
      _AttachOption(
        icon: Icons.photo_library_rounded,
        color: Color(0xFF2563EB),
        label: tr('المعرض', 'Galerie'),
        onTap: pickFromGallery,
      ),
      _AttachOption(
        icon: Icons.event_rounded,
        color: Color(0xFFF43F5E),
        label: tr('مناسبة', 'Événement'),
        onTap: createEvent,
      ),
      if (isStaff)
        _AttachOption(
          icon: Icons.poll_rounded,
          color: Color(0xFFF59E0B),
          label: tr('استطلاع رأي', 'Sondage'),
          onTap: showPollSheet,
        ),
      _AttachOption(
        icon: Icons.insert_drive_file_rounded,
        color: Color(0xFF7C3AED),
        label: tr('مستند', 'Document'),
        onTap: pickDocument,
      ),
    ];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      // Opens tall enough to show the gallery strip without scrolling.
      builder: (c) => DraggableScrollableSheet(
        initialChildSize: 0.8,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, scrollController) => SafeArea(
          child: SingleChildScrollView(
            controller: scrollController,
            padding: EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Color(0xFFE6EBF2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                SizedBox(height: 18),
                GridView.builder(
                  shrinkWrap: true,
                  physics: NeverScrollableScrollPhysics(),
                  itemCount: options.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 14,
                    crossAxisSpacing: 4,
                    childAspectRatio: 0.8,
                  ),
                  itemBuilder: (_, i) => _attachTile(c, options[i]),
                ),
                SizedBox(height: 12),
                if (defaultTargetPlatform != TargetPlatform.android)
                  _RecentMediaStrip(
                  onPick: (bytes, name) {
                    Navigator.pop(c);
                    sendPickedImage(bytes, name);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _attachTile(BuildContext sheet, _AttachOption o) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () {
        Navigator.pop(sheet);
        o.onTap();
      },
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: o.color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(o.icon, color: o.color, size: 26),
          ),
          SizedBox(height: 6),
          Text(
            o.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: chatLook.value.text,
            ),
          ),
        ],
      ),
    );
  }

  /// Sends a picked photo; the limit is 7 MB, as for the other photos.
  Future<void> sendPickedImage(Uint8List bytes, String name) async {
    if (bytes.length > 7 * 1024 * 1024) {
      setState(
        () => error = tr('الصورة أكبر من 7 ميغابايت.', 'L’image dépasse 7 Mo.'),
      );
      return;
    }
    await send(image: bytes, imageName: name);
  }

  /// Photo from the camera.
  Future<void> takePhoto() async {
    try {
      if (kIsWeb) {
        // On web, use file picker for image
        await pickFromGallery();
      } else {
        final picked = await ImagePicker().pickImage(
          source: ImageSource.camera,
        );
        if (picked == null) return;
        await sendPickedImage(await picked.readAsBytes(), picked.name);
      }
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    }
  }

  /// Photo or video from the gallery (videos use the video path).
  Future<void> pickFromGallery() async {
    try {
      if (kIsWeb) {
        // On web, use file picker
        final picked = await NativeFilePicker.pickDocument();
        if (picked == null) return;
        final bytes = NativeFilePicker.webFiles[picked.path] ?? Uint8List(0);
        if (bytes.isEmpty) return;
        final lower = picked.name.toLowerCase();
        final isVideo = [
          '.mp4',
          '.mov',
          '.mkv',
          '.m4v',
          '.3gp',
        ].any(lower.endsWith);
        if (isVideo) {
          await pickVideo(ImageSource.gallery, preset: null);
        } else {
          await sendPickedImage(bytes, picked.name);
        }
      } else {
        final picked = await ImagePicker().pickMedia();
        if (picked == null) return;
        final lower = picked.name.toLowerCase();
        final isVideo =
            (picked.mimeType ?? '').startsWith('video/') ||
            ['.mp4', '.mov', '.m4v', '.3gp'].any(lower.endsWith);
        if (isVideo) {
          await pickVideo(ImageSource.gallery, preset: picked);
        } else {
          await sendPickedImage(await picked.readAsBytes(), picked.name);
        }
      }
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    }
  }

  /// Adds a line to the message box (keeping what was typed) and sends it.
  Future<void> sendLine(String line) async {
    final prev = input.text.trim();
    input.text = prev.isEmpty ? line : '$prev\n$line';
    await send();
  }

  /// Sends the phone's current position as a map link.
  Future<void> shareLocation() async {
    if (kIsWeb) {
      setState(
        () => error = tr(
          'خدمة الموقع غير متاحة على الويب.',
          'La localisation n\'est pas disponible sur le web.',
        ),
      );
      return;
    }
    try {
      if (!await geo.Geolocator.isLocationServiceEnabled()) {
        setState(
          () => error = tr(
            'فعّل خدمة الموقع في جهازك.',
            'Active la localisation sur ton téléphone.',
          ),
        );
        return;
      }
      var perm = await geo.Geolocator.checkPermission();
      if (perm == geo.LocationPermission.denied) {
        perm = await geo.Geolocator.requestPermission();
      }
      if (perm == geo.LocationPermission.denied ||
          perm == geo.LocationPermission.deniedForever) {
        setState(
          () => error = tr(
            'اسمح للتطبيق بالوصول إلى موقعك من الإعدادات.',
            'Autorise la localisation dans les réglages.',
          ),
        );
        return;
      }
      final pos = await geo.Geolocator.getCurrentPosition(
        locationSettings: geo.LocationSettings(
          accuracy: geo.LocationAccuracy.high,
        ),
      );
      final lat = pos.latitude.toStringAsFixed(6);
      final lng = pos.longitude.toStringAsFixed(6);
      await sendLine(
        tr(
          '📍 موقعي: https://maps.google.com/?q=$lat,$lng',
          '📍 Ma position : https://maps.google.com/?q=$lat,$lng',
        ),
      );
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    }
  }

  /// Shares one of the phone's contacts (name and first number).
  Future<void> shareContact() async {
    if (kIsWeb) return;
    try {
      if (!await fc.FlutterContacts.requestPermission(readonly: true)) {
        setState(
          () => error = tr(
            'اسمح للتطبيق بالوصول إلى جهات الاتصال.',
            'Autorise l’accès aux contacts.',
          ),
        );
        return;
      }
      final all = await fc.FlutterContacts.getContacts(withProperties: true);
      final withPhone = all.where((c) => c.phones.isNotEmpty).toList();
      if (!mounted) return;
      final chosen = await showModalBottomSheet<fc.Contact>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        builder: (_) => _ContactPickerSheet(contacts: withPhone),
      );
      if (chosen == null) return;
      final name = chosen.displayName ?? '';
      await sendLine('👤 $name — ${chosen.phones.first.number}');
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    }
  }

  /// A short event: a title and a date, sent as a highlighted line.
  Future<void> createEvent() async {
    final titleC = TextEditingController();
    DateTime? date;
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setD) => AlertDialog(
          title: Text(tr('مناسبة جديدة', 'Nouvel événement')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: titleC,
                decoration: InputDecoration(
                  hintText: tr('عنوان المناسبة', 'Titre de l’événement'),
                ),
              ),
              SizedBox(height: 12),
              OutlinedButton.icon(
                icon: Icon(Icons.calendar_today_rounded, size: 18),
                label: Text(
                  date == null
                      ? tr('اختر التاريخ', 'Choisir la date')
                      : _chatDateLabel(date!),
                ),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: date ?? DateTime.now(),
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(Duration(days: 730)),
                  );
                  if (d != null) setD(() => date = d);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(tr('إلغاء', 'Annuler')),
            ),
            FilledButton(
              onPressed: () {
                final t = titleC.text.trim();
                if (t.isEmpty || date == null) return;
                Navigator.pop(dialogContext, '$t — ${_chatDateLabel(date!)}');
              },
              child: Text(tr('إرسال', 'Envoyer')),
            ),
          ],
        ),
      ),
    );
    titleC.dispose();
    if (result == null) return;
    await sendLine('📅 ${tr('مناسبة', 'Événement')}: $result');
  }

  /// A video from the gallery, or recorded with the camera. Up to 50 MB.
  Future<void> pickVideo(ImageSource source, {XFile? preset}) async {
    final g0 = group;
    final user = me;
    if (g0 == null || user == null) return;
    if (kIsWeb) {
      setState(
        () => error = tr(
          tr(
            'رفع الفيديو متاح في التطبيق على الهاتف.',
            'L’envoi de vidéos est disponible dans l’application sur téléphone.',
          ),
          'L’envoi de vidéos est disponible dans l’application sur téléphone.',
        ),
      );
      return;
    }
    try {
      final picked = preset ?? await ImagePicker().pickVideo(source: source);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 50 * 1024 * 1024) {
        setState(
          () => error = tr(
            tr(
              'الفيديو أكبر من 50 ميغابايت. سجّله بجودة أقل.',
              'La vidéo dépasse 50 Mo. Enregistre-la en qualité inférieure.',
            ),
            'La vidéo dépasse 50 Mo. Enregistre-la en qualité inférieure.',
          ),
        );
        return;
      }
      final ext = picked.name.contains('.')
          ? picked.name.split('.').last
          : 'mp4';
      final pending = _PendingVideo(name: picked.name, total: bytes.length);
      setState(() {
        sending = true;
        error = '';
        pendingVideo = pending;
      });
      scrollToEnd();
      final caption = input.text;
      await repo.sendChatVideo(
        groupId: g0.id,
        senderId: user.id,
        senderName: user.name,
        bytes: bytes,
        extension: ext,
        caption: caption,
        onProgress: (sent, total) {
          if (mounted) setState(() => pending.sent = sent);
        },
      );
      input.clear();
      if (mounted) setState(() => pendingVideo = null);
      await refresh();
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          final p = pendingVideo;
          if (p != null) {
            p.error = friendlyApiError(e);
          } else {
            error = friendlyApiError(e);
          }
        });
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  /// Choose the look of the chat: dark (Tajawal), day (Cairo), or pinned (Almarai).
  /// The teacher or admin sets the look for everyone in the group.
  Future<void> saveGroupLook(ChatLook look) async {
    final g = group;
    if (g == null) return;
    try {
      await repo.updateChatGroup(g.id, chatLook: look.id);
      chatLook.value = look;
      await load();
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    }
  }

  /// Shows a reminder when the monthly group subscription ends within 5 days.
  Widget? renewBadge() {
    if (isStaff) return null;
    final days = LearnScope.of(context).groupRenewDaysLeft(widget.group.id);
    if (days == null) return null;
    return Container(
      margin: EdgeInsets.only(top: 3),
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Color(0xFF2563EB),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        tr(
          'متبقي $days ${days == 1 ? 'يوم' : 'أيام'} • جدّد اشتراكك لكي لا تفقد الخدمة',
          'Il reste $days ${days == 1 ? 'jour' : 'jours'} • renouvelle ton abonnement pour ne pas perdre le service',
        ),
        style: TextStyle(
          color: Color(0xFF3A2A00),
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  void pickLook() {
    if (ChatLook.all.length == 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              tr(
                'كل المحادثات بلون واحد.',
                'Toutes les conversations ont une seule couleur.',
              ),
              'Toutes les conversations ont une seule couleur.',
            ),
          ),
        ),
      );
      return;
    }
    if (!isStaff) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              tr(
                'الأستاذ هو من يختار لون المحادثة.',
                'L’enseignant choisit la couleur de la conversation.',
              ),
              'L’enseignant choisit la couleur de la conversation.',
            ),
          ),
        ),
      );
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: ValueListenableBuilder<ChatLook>(
          valueListenable: chatLook,
          builder: (c2, current, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final look in ChatLook.all)
                ListTile(
                  leading: CircleAvatar(backgroundColor: look.accent),
                  title: Text(look.title),
                  subtitle: Text(look.font),
                  trailing: current.id == look.id
                      ? const Icon(Icons.check_rounded, color: Eps.blue)
                      : null,
                  onTap: () async {
                    Navigator.pop(c);
                    await saveGroupLook(look);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The class: every student with an active subscription to this subject.
  /// Opens the group info page (description, members, media, settings).
  Future<void> openInfo() async {
    final g = group;
    if (g == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GroupInfoScreen(
          group: g,
          subjectName: widget.subjectName,
          messages: messages,
          isStaff: isStaff,
        ),
      ),
    );
    if (mounted) await load();
  }

  Future<void> showMembers() async {
    final members = await repo.subjectStudents(widget.group.subjectId);
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _bar,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.all(12),
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(4, 4, 4, 10),
              child: Text(
                tr(
                  tr(
                    'أفراد المجموعة (${members.length})',
                    'Membres du groupe (${members.length})',
                  ),
                  'Membres du groupe (${members.length})',
                ),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (members.isEmpty)
              Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  tr(
                    tr(
                      'لا يوجد طلاب مشتركون بعد.',
                      'Aucun étudiant inscrit pour le moment.',
                    ),
                    'Aucun étudiant inscrit pour le moment.',
                  ),
                  style: TextStyle(color: _muted),
                ),
              ),
            for (final m in members)
              ListTile(
                leading: _Avatar(name: m.name, photo: m.photo, radius: 20),
                title: Text(m.name, style: TextStyle(color: Colors.white)),
              ),
          ],
        ),
      ),
    );
  }

  bool get lockedOut {
    final learn = LearnScope.read(context);
    return !isStaff && !learn.canOpenGroup(widget.group);
  }

  Future<void> load() async {
    // A student who did not subscribe to the subject cannot open its group.
    if (lockedOut) {
      if (mounted) setState(() => loading = false);
      return;
    }
    // Show the kept messages at once, then update them from the server.
    final cachedGroup = group?.id ?? await _cachedGroupId();
    if (cachedGroup != null && messages.isEmpty) {
      final cached = await ChatCache.load(cachedGroup);
      if (cached.isNotEmpty && mounted) {
        setState(() {
          messages = cached;
          loading = false;
        });
        scrollToEnd(animated: false);
      }
    }
    try {
      final g = await repo.chatGroupById(widget.group.id);
      // Only the newest messages: the rest load when the student scrolls up.
      final wasShowing = messages.isNotEmpty;
      final list = await repo.chatMessages(g.id, limit: 80);
      final merged = mergeMessages(messages, list);
      final r = await repo.chatReactions([for (final m in list) m.id]);
      final pv = await repo.pollVotes([
        for (final m in list)
          if (m.pollQuestion.isNotEmpty) m.id,
      ]);
      await ChatCache.save(g.id, merged);
      final who = await repo.usersById([for (final m in merged) m.senderId]);
      // The group's own color applies to everyone in it.
      chatLook.value = ChatLook.byId(g.chatLook);
      if (mounted) {
        setState(() {
          people = who;
          group = g;
          // Merge instead of replacing: what is shown stays on screen.
          messages = merged;
          reactions = groupReactions(r);
          pollVotes = groupPollVotes(pv);
          loading = false;
          error = '';
        });
        if (!wasShowing) scrollToEnd(animated: false);
      }
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          loading = false;
          error = tr(
            tr(
              'تعذر فتح المجموعة: ${friendlyApiError(e)}',
              'Impossible d’ouvrir le groupe : ${friendlyApiError(e)}',
            ),
            'Impossible d’ouvrir le groupe : ${friendlyApiError(e)}',
          );
        });
      }
    }
  }

  int pollTick = 0;
  bool loadingOlder = false;
  bool hasOlder = true;
  // Marks the "load older" row at the top of the list.
  final Object _olderRow = Object();

  /// True when the list is at (or very near) its newest message.
  bool get nearBottom =>
      !scroll.hasClients ||
      scroll.position.maxScrollExtent - scroll.position.pixels < 160;

  /// Older messages, a page at a time, when the student scrolls to the top.
  Future<void> loadOlder() async {
    final g = group;
    if (g == null || loadingOlder || !hasOlder || messages.isEmpty) return;
    loadingOlder = true;
    final oldest = messages.first;
    final oldExtent = scroll.hasClients ? scroll.position.maxScrollExtent : 0;
    try {
      final older = await repo.chatMessages(
        g.id,
        limit: 40,
        before: oldest.createdAt,
        beforeId: oldest.id,
      );
      if (older.isEmpty) {
        hasOlder = false;
      }
      final known = {for (final m in messages) m.id};
      // A page with nothing new means no more history: stop asking.
      if (older.every((m) => known.contains(m.id))) {
        hasOlder = false;
      }
      if (mounted && older.any((m) => !known.contains(m.id))) {
        setState(() => messages = mergeMessages(older, messages));
        // Keep the reading position where it was.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (scroll.hasClients) {
            final added = scroll.position.maxScrollExtent - oldExtent;
            scroll.jumpTo(scroll.position.pixels + added);
          }
        });
      }
    } on Object catch (e) {
      if (mounted)
        setState(
          () => error = tr(
            tr(
              'تعذر تحميل الرسائل الأقدم: ${friendlyApiError(e)}',
              'Impossible de charger les anciens messages : ${friendlyApiError(e)}',
            ),
            'Impossible de charger les anciens messages : ${friendlyApiError(e)}',
          ),
        );
    } finally {
      loadingOlder = false;
      // Refresh the "load older" row (it hides when there is no more history).
      if (mounted) setState(() {});
    }
  }

  Future<String?> _cachedGroupId() async {
    try {
      final g = await repo.chatGroupById(widget.group.id);
      return g.id;
    } on Object {
      return null;
    }
  }

  Future<void> refresh() async {
    final g = group;
    if (g == null || !mounted) return;
    try {
      final last = messages.isEmpty ? null : messages.last.createdAt;
      final fresh = await repo.chatMessages(g.id, after: last);
      final lockNow = await repo.chatGroupById(widget.group.id);
      // Nothing new: do not rebuild the screen (it must stay still).
      final changed =
          fresh.isNotEmpty ||
          lockNow.locked != g.locked ||
          lockNow.active != g.active ||
          lockNow.name != g.name ||
          lockNow.description != g.description;
      // Reactions and poll votes refresh about every 30 seconds when nothing new arrives.
      pollTick++;
      if (!changed && pollTick % 8 != 0) return;
      final merged = mergeMessages(messages, fresh);
      final r = await repo.chatReactions([for (final m in messages) m.id]);
      final pv = await repo.pollVotes([
        for (final m in [...messages, ...fresh])
          if (m.pollQuestion.isNotEmpty) m.id,
      ]);
      final newPeople = fresh.any((m) => !people.containsKey(m.senderId))
          ? await repo.usersById([for (final m in fresh) m.senderId])
          : <String, ({String name, String photo})>{};
      if (mounted) {
        setState(() {
          people = {...people, ...newPeople};
          messages = merged;
          group = lockNow;
          reactions = groupReactions(r);
          pollVotes = groupPollVotes(pv);
        });
        // Follow the newest message only when the student is already at the bottom.
        if (fresh.isNotEmpty && nearBottom) scrollToEnd();
      }
    } on Object {
      // A missed poll is retried in a few seconds.
    }
  }

  Map<String, List<EpsChatReaction>> groupReactions(
    List<EpsChatReaction> list,
  ) {
    final out = <String, List<EpsChatReaction>>{};
    for (final r in list) {
      out.putIfAbsent(r.messageId, () => []).add(r);
    }
    return out;
  }

  Future<void> react(EpsChatMessage m, String emoji) async {
    final user = me;
    if (user == null) return;
    final mine = (reactions[m.id] ?? const <EpsChatReaction>[])
        .where((r) => r.userId == user.id)
        .firstOrNull;
    try {
      await repo.toggleChatReaction(
        messageId: m.id,
        userId: user.id,
        emoji: emoji,
        removeSame: mine?.emoji == emoji,
      );
      await refresh();
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    }
  }

  /// The teacher writes a question and its options, then sends it to the group.
  void showPollSheet() {
    final question = TextEditingController();
    final options = [TextEditingController(), TextEditingController()];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _bar,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.of(c).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tr(tr('استطلاع رأي', 'Sondage'), 'Sondage'),
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
                SizedBox(height: 10),
                TextField(
                  controller: question,
                  style: TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: tr(tr('السؤال', 'Question'), 'Question'),
                    hintStyle: TextStyle(color: _muted),
                  ),
                ),
                for (var i = 0; i < options.length; i++)
                  Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: TextField(
                      controller: options[i],
                      style: TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: tr(
                          tr('الخيار ${i + 1}', 'Option ${i + 1}'),
                          'Option ${i + 1}',
                        ),
                        hintStyle: TextStyle(color: _muted),
                      ),
                    ),
                  ),
                if (options.length < 5)
                  TextButton.icon(
                    onPressed: () =>
                        setSheet(() => options.add(TextEditingController())),
                    icon: Icon(Icons.add_rounded, color: _accent),
                    label: Text(
                      tr(
                        tr('إضافة خيار', 'Ajouter une option'),
                        'Ajouter une option',
                      ),
                      style: TextStyle(color: _accent),
                    ),
                  ),
                SizedBox(height: 8),
                FilledButton(
                  onPressed: () {
                    final q = question.text.trim();
                    final list = [
                      for (final o in options) o.text.trim(),
                    ].where((o) => o.isNotEmpty).toList();
                    if (q.isEmpty || list.length < 2) {
                      ScaffoldMessenger.of(c).showSnackBar(
                        SnackBar(
                          content: Text(
                            tr(
                              tr(
                                'اكتب السؤال وخيارين على الأقل',
                                'Écris la question et au moins deux options',
                              ),
                              'Écris la question et au moins deux options',
                            ),
                          ),
                        ),
                      );
                      return;
                    }
                    Navigator.pop(c);
                    sendPoll(q, list);
                  },
                  child: Text(
                    tr(
                      tr('إرسال الاستطلاع', 'Envoyer le sondage'),
                      'Envoyer le sondage',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> sendPoll(String question, List<String> options) async {
    final g = group;
    final user = me;
    if (g == null || user == null) return;
    try {
      await repo.sendChatPoll(
        groupId: g.id,
        senderId: user.id,
        senderName: user.name,
        question: question,
        options: options,
      );
      await refresh();
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    }
  }

  /// A student or teacher picks an option; choosing again changes the vote.
  Future<void> vote(EpsChatMessage m, int option) async {
    final user = me;
    if (user == null) return;
    try {
      await repo.votePoll(messageId: m.id, userId: user.id, option: option);
      final pv = await repo.pollVotes([m.id]);
      if (mounted) {
        setState(() {
          pollVotes = {...pollVotes, m.id: groupPollVotes(pv)[m.id] ?? []};
        });
      }
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    }
  }

  /// The student edits or deletes the messages they sent; staff delete any.
  Future<void> editMessage(EpsChatMessage m) async {
    final controller = TextEditingController(text: m.body);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          tr(tr('تعديل الرسالة', 'Modifier le message'), 'Modifier le message'),
        ),
        content: TextField(
          controller: controller,
          maxLines: 4,
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr(tr('إلغاء', 'Annuler'), 'Annuler')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(tr(tr('حفظ', 'Enregistrer'), 'Enregistrer')),
          ),
        ],
      ),
    );
    if (ok != true || controller.text.trim().isEmpty) return;
    try {
      await repo.updateChatMessageBody(m.id, controller.text);
      await refresh();
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    }
  }

  Future<void> removeMessage(EpsChatMessage m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          tr(
            tr('حذف الرسالة؟', 'Supprimer le message ?'),
            'Supprimer le message ?',
          ),
        ),
        content: Text(
          tr(
            tr(
              'ستُحذف للجميع ولا يمكن استرجاعها.',
              'Il sera supprimé pour tout le monde, sans possibilité de le récupérer.',
            ),
            'Il sera supprimé pour tout le monde, sans possibilité de le récupérer.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(tr(tr('إلغاء', 'Annuler'), 'Annuler')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(
              tr(tr('حذف', 'Supprimer'), 'Supprimer'),
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await repo.deleteChatMessage(m.id);
      if (mounted) {
        setState(() => messages = messages.where((x) => x.id != m.id).toList());
      }
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    }
  }

  void showReactions(EpsChatMessage m) {
    final mine = me?.id == m.senderId;
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 14,
            runSpacing: 14,
            children: [
              if (mine && m.body.isNotEmpty && m.imageUrl.isEmpty)
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(c);
                    editMessage(m);
                  },
                  icon: Icon(Icons.edit_outlined),
                  label: Text(tr(tr('تعديل', 'Modifier'), 'Modifier')),
                ),
              if (mine || isStaff)
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(c);
                    removeMessage(m);
                  },
                  icon: Icon(Icons.delete_outline_rounded, color: Colors.red),
                  label: Text(
                    tr(tr('حذف', 'Supprimer'), 'Supprimer'),
                    style: TextStyle(color: Colors.red),
                  ),
                ),
              TextButton.icon(
                onPressed: () {
                  Navigator.pop(c);
                  setState(() => replyingTo = m);
                },
                icon: Icon(Icons.reply_rounded),
                label: Text(tr(tr('رد', 'Répondre'), 'Répondre')),
              ),
              if (isStaff)
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(c);
                    pinMessage(m);
                  },
                  icon: Icon(
                    group?.pinnedId == m.id
                        ? Icons.push_pin_outlined
                        : Icons.push_pin_rounded,
                  ),
                  label: Text(
                    group?.pinnedId == m.id
                        ? tr(tr('إلغاء التثبيت', 'Désépingler'), 'Désépingler')
                        : tr(tr('تثبيت', 'Épingler'), 'Épingler'),
                  ),
                ),
              for (final e in _reactionEmojis)
                InkWell(
                  onTap: () {
                    Navigator.pop(c);
                    react(m, e);
                  },
                  child: Text(e, style: TextStyle(fontSize: 30)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // Recording: a live level line, pause and resume, cancel, and send.
  bool paused = false;
  final List<double> levels = [];
  StreamSubscription<Amplitude>? ampSub;
  Timer? ticker;
  int elapsed = 0;
  DateTime? recordStarted;

  Future<void> toggleRecording() async {
    if (recording) {
      await finishRecording();
    } else {
      await startRecording();
    }
  }

  Future<void> startRecording() async {
    final g = group;
    final user = me;
    if (g == null || user == null) return;
    if (kIsWeb) {
      setState(
        () => error = tr(
          tr(
            'التسجيل الصوتي متاح في التطبيق على الهاتف.',
            'L’enregistrement vocal est disponible dans l’application sur téléphone.',
          ),
          'L’enregistrement vocal est disponible dans l’application sur téléphone.',
        ),
      );
      return;
    }
    try {
      if (!await recorder.hasPermission()) {
        setState(
          () => error = tr(
            tr(
              'اسمح للتطبيق باستخدام الميكروفون من الإعدادات.',
              'Autorise l’application à utiliser le micro dans les réglages.',
            ),
            'Autorise l’application à utiliser le micro dans les réglages.',
          ),
        );
        return;
      }
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await recorder.start(
        RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      recordStarted = DateTime.now();
      setState(() {
        recording = true;
        paused = false;
        levels.clear();
        elapsed = 0;
        error = '';
      });
      // The level of the sound, about ten times a second.
      ampSub = recorder
          .onAmplitudeChanged(const Duration(milliseconds: 110))
          .listen((a) {
            if (!mounted || paused) return;
            final level = ((a.current + 50) / 50).clamp(0.0, 1.0).toDouble();
            setState(() {
              levels.add(level);
              if (levels.length > 36) levels.removeAt(0);
            });
          });
      ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || paused) return;
        setState(() => elapsed++);
      });
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          recording = false;
          error = friendlyApiError(e);
        });
      }
    }
  }

  Future<void> togglePause() async {
    try {
      if (paused) {
        await recorder.resume();
      } else {
        await recorder.pause();
      }
      if (mounted) setState(() => paused = !paused);
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    }
  }

  /// Stops and throws the recording away.
  Future<void> cancelRecording() async {
    ampSub?.cancel();
    ticker?.cancel();
    try {
      await recorder.cancel();
    } on Object {
      // Nothing to cancel is fine.
    }
    if (mounted) {
      setState(() {
        recording = false;
        paused = false;
        levels.clear();
      });
    }
  }

  /// Stops the recording and sends it to the group.
  Future<void> finishRecording() async {
    final g = group;
    final user = me;
    if (g == null || user == null) return;
    ampSub?.cancel();
    ticker?.cancel();
    final seconds = elapsed;
    try {
      final path = await recorder.stop();
      setState(() {
        recording = false;
        paused = false;
        levels.clear();
      });
      if (path == null) return;
      final bytes = await File(path).readAsBytes();
      if (bytes.length > 7 * 1024 * 1024) {
        setState(
          () => error = tr(
            tr('التسجيل طويل جداً.', 'L’enregistrement est trop long.'),
            'L’enregistrement est trop long.',
          ),
        );
        return;
      }
      setState(() => sending = true);
      await repo.sendChatVoice(
        groupId: g.id,
        senderId: user.id,
        senderName: user.name,
        bytes: bytes,
        seconds: seconds,
        extension: 'm4a',
      );
      await refresh();
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          recording = false;
          error = friendlyApiError(e);
        });
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  static String clock(int s) =>
      '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  /// The bar shown while recording: the level line, the time, and the controls.
  Widget recordingBar() {
    return Container(
      margin: EdgeInsets.fromLTRB(8, 0, 8, 6),
      padding: EdgeInsets.fromLTRB(4, 4, 4, 4),
      decoration: BoxDecoration(
        color: Color(0xFFE8F1FF),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: tr(
              tr('إلغاء التسجيل', 'Annuler l’enregistrement'),
              'Annuler l’enregistrement',
            ),
            icon: Icon(Icons.delete_outline_rounded, color: Color(0xFFE53935)),
            onPressed: cancelRecording,
          ),
          Expanded(
            child: SizedBox(
              height: 36,
              child: CustomPaint(
                painter: _LevelPainter(levels, paused),
                size: Size.infinite,
              ),
            ),
          ),
          SizedBox(width: 6),
          Text(
            clock(elapsed),
            style: TextStyle(
              color: chatLook.value.text,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          IconButton(
            tooltip: paused
                ? tr(
                    tr('متابعة التسجيل', 'Reprendre l’enregistrement'),
                    'Reprendre l’enregistrement',
                  )
                : tr(tr('إيقاف مؤقت', 'Pause'), 'Pause'),
            icon: Icon(
              paused ? Icons.mic_rounded : Icons.pause_rounded,
              color: chatLook.value.text,
            ),
            onPressed: togglePause,
          ),
          IconButton(
            tooltip: tr(tr('إرسال', 'Envoyer'), 'Envoyer'),
            icon: Icon(Icons.send_rounded, color: _accent),
            onPressed: finishRecording,
          ),
        ],
      ),
    );
  }

  /// The short sound played when a message is sent.
  final sendPlayer = AudioPlayer();

  void playSendSound() {
    try {
      sendPlayer.play(AssetSource('sounds/send.wav'));
    } on Object {
      // Sound is optional.
    }
  }

  // Playback speed cycles 1x → 1.5x → 2x → 1x.
  double voiceRate = 1;

  Future<void> cycleVoiceRate() async {
    final next = voiceRate == 1 ? 1.5 : (voiceRate == 1.5 ? 2.0 : 1.0);
    setState(() => voiceRate = next);
    try {
      await player.setPlaybackRate(next);
    } on Object catch (_) {
      // The note keeps playing at its current speed.
    }
  }

  Future<void> playVoice(String url) async {
    // Tapping the note that is playing stops it.
    if (playingVoice == url) {
      await player.stop();
      if (mounted) setState(() => playingVoice = null);
      return;
    }
    try {
      await player.stop();
      if (mounted) {
        setState(() {
          playingVoice = url;
          openedVoices.add(url);
        });
      }
      await player.play(UrlSource(url));
      await player.setPlaybackRate(voiceRate);
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          playingVoice = null;
          error = friendlyApiError(e);
        });
      }
    }
  }

  void scrollToEnd({bool animated = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!scroll.hasClients) return;
      final end = scroll.position.maxScrollExtent;
      if (animated) {
        scroll.animateTo(
          end,
          duration: Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      } else {
        scroll.jumpTo(end);
      }
    });
  }

  Future<void> send({Uint8List? image, String? imageName}) async {
    final g = group;
    final user = me;
    final text = input.text.trim();
    if (g == null || user == null) return;
    if (text.isEmpty && image == null) return;
    setState(() {
      sending = true;
      error = '';
    });
    try {
      await repo.sendChatMessage(
        groupId: g.id,
        senderId: user.id,
        senderName: user.name,
        body: text,
        image: image,
        imageName: imageName,
        replyToId: replyingTo?.id,
        isTopic: topicMode && isStaff,
      );
      replyingTo = null;
      topicMode = false;
      input.clear();
      playSendSound();
      await refresh();
    } on Object catch (e) {
      if (mounted) {
        setState(() => error = friendlyApiError(e));
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  /// A document from the phone, sent with the caption typed in the box.
  Future<void> pickDocument() async {
    final g = group;
    final user = me;
    if (g == null || user == null) return;
    final picked = await NativeFilePicker.pickDocument();
    if (picked == null) return;
    final bytes =
        NativeFilePicker.webFiles[picked.path] ??
        await File(picked.path).readAsBytes();
    if (bytes.length > 25 * 1024 * 1024) {
      setState(
        () => error = tr(
          tr('الملف أكبر من 25 ميغابايت.', 'Le fichier dépasse 25 Mo.'),
          'Le fichier dépasse 25 Mo.',
        ),
      );
      return;
    }
    setState(() {
      sending = true;
      error = '';
    });
    try {
      await repo.sendChatFile(
        groupId: g.id,
        senderId: user.id,
        senderName: user.name,
        bytes: bytes,
        fileName: picked.name,
        caption: input.text,
      );
      input.clear();
      await refresh();
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> pickImage() async {
    final picked = await NativeFilePicker.pickImage();
    if (picked == null) return;
    final bytes =
        NativeFilePicker.webFiles[picked.path] ??
        await File(picked.path).readAsBytes();
    if (bytes.length > 7 * 1024 * 1024) {
      setState(
        () => error = tr(
          tr('الصورة أكبر من 7 ميغابايت.', 'L’image dépasse 7 Mo.'),
          'L’image dépasse 7 Mo.',
        ),
      );
      return;
    }
    await send(image: bytes, imageName: picked.name);
  }

  Future<void> toggleLock() async {
    final g = group;
    if (g == null) return;
    try {
      final user = me;
      await repo.setChatLockedAnnounced(
        groupId: g.id,
        senderId: user?.id ?? '',
        senderName: user?.name ?? '',
        locked: !g.locked,
      );
      await load();
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = group;
    final user = me;
    final locked = g?.locked ?? false;
    final canPost = isStaff || !locked;
    final typing = input.text.trim().isNotEmpty;
    // The list: a date line before the first message of each day.
    final rows = <Object>[];
    // The first row loads the older messages (no reliance on scrolling alone).
    if (hasOlder && messages.isNotEmpty) rows.add(_olderRow);
    DateTime? lastDay;
    for (final m in messages) {
      final d = m.createdAt.toLocal();
      final day = DateTime(d.year, d.month, d.day);
      if (lastDay != day) {
        rows.add(day);
        lastDay = day;
      }
      rows.add(m);
    }
    return Scaffold(
      backgroundColor: _wall,
      body: SafeArea(
        child: Column(
          children: [
            // Header: back, group name and state, and the lock for the teacher.
            // Header (WhatsApp-style, Epsilon blue): back, group picture, name and
            // online count, and a three-dot menu for the group's settings.
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(bottom: BorderSide(color: Color(0xFFE6EBF2))),
              ),
              padding: EdgeInsets.fromLTRB(2, 4, 4, 6),
              child: Row(
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.arrow_back_rounded, color: _accent),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  _GroupLogo(name: _title, color: _accent),
                  SizedBox(width: 10),
                  Expanded(
                    child: GestureDetector(
                      onTap: openInfo,
                      behavior: HitTestBehavior.opaque,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: chatLook.value.text,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            [
                              if (online > 0) '$online متصل',
                              locked
                                  ? 'مقفلة • الأستاذ يتكلم'
                                  : 'مفتوحة للأسئلة',
                            ].join(' • '),
                            style: TextStyle(color: _muted, fontSize: 12),
                          ),
                          ?renewBadge(),
                        ],
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: tr(tr('خيارات', 'Options'), 'Options'),
                    icon: Icon(
                      Icons.more_vert_rounded,
                      color: chatLook.value.text,
                    ),
                    onSelected: (v) {
                      if (v == 'look') pickLook();
                      if (v == 'lock') toggleLock();
                      if (v == 'info') openInfo();
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'info',
                        child: Text(
                          tr(
                            tr('معلومات المجموعة', 'Infos du groupe'),
                            'Infos du groupe',
                          ),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'look',
                        child: Text(
                          tr(
                            tr('شكل المحادثة', 'Apparence de la conversation'),
                            'Apparence de la conversation',
                          ),
                        ),
                      ),
                      if (isStaff)
                        PopupMenuItem(
                          value: 'lock',
                          child: Text(
                            locked
                                ? tr(
                                    tr('فتح المجموعة', 'Ouvrir le groupe'),
                                    'Ouvrir le groupe',
                                  )
                                : tr(
                                    tr('قفل المجموعة', 'Fermer le groupe'),
                                    'Fermer le groupe',
                                  ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (!lockedOut) pinnedBar(),
            if (lockedOut)
              Expanded(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      tr(
                        tr(
                          'هذه المجموعة للمشتركين في المادة. اشترك فيها لفتحها وطرح أسئلتك.',
                          'Ce groupe est réservé aux abonnés de la matière. Abonne-toi pour y accéder et poser tes questions.',
                        ),
                        'Ce groupe est réservé aux abonnés de la matière. Abonne-toi pour y accéder et poser tes questions.',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: _muted,
                        height: 1.6,
                      ),
                    ),
                  ),
                ),
              )
            else if (loading)
              Expanded(child: Center(child: CircularProgressIndicator()))
            else
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // The chat wallpaper behind the messages.
                    const RepaintBoundary(
                      child: CustomPaint(painter: _ChatWallPainter()),
                    ),
                    ListView.builder(
                      controller: scroll,
                      padding: EdgeInsets.fromLTRB(10, 10, 10, 10),
                      itemCount: rows.length + (pendingVideo == null ? 0 : 1),
                      itemBuilder: (context, i) {
                        if (i >= rows.length) {
                          return _PendingVideoBubble(
                            pending: pendingVideo!,
                            onDismiss: () =>
                                setState(() => pendingVideo = null),
                          );
                        }
                        final row = rows[i];
                        if (identical(row, _olderRow)) {
                          return Center(
                            child: TextButton.icon(
                              onPressed: loadingOlder ? null : loadOlder,
                              icon: loadingOlder
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.expand_less_rounded,
                                      size: 18,
                                    ),
                              label: Text(
                                loadingOlder
                                    ? tr(
                                        tr('جارٍ التحميل...', 'Chargement...'),
                                        'Chargement...',
                                      )
                                    : tr(
                                        tr(
                                          'تحميل رسائل أقدم',
                                          'Charger les anciens messages',
                                        ),
                                        'Charger les anciens messages',
                                      ),
                                style: TextStyle(fontSize: 11, color: _accent),
                              ),
                            ),
                          );
                        }
                        if (row is DateTime) {
                          return _DaySeparator(day: row);
                        }
                        final m = row as EpsChatMessage;
                        final idx = messages.indexOf(m);
                        final prev = idx > 0 ? messages[idx - 1] : null;
                        // Same sender within 5 minutes: no repeated name, like WhatsApp.
                        final sameRun =
                            prev != null &&
                            prev.senderId == m.senderId &&
                            m.createdAt.difference(prev.createdAt).inMinutes <
                                5;
                        final who = people[m.senderId];
                        return _Bubble(
                          message: m,
                          playingVoice: playingVoice,
                          openedVoices: openedVoices,
                          onReply: () => setState(() => replyingTo = m),
                          avatarName: who?.name ?? m.senderName,
                          avatarPhoto: who?.photo ?? '',
                          mine: user != null && m.senderId == user.id,
                          reactions: reactions[m.id] ?? [],
                          quoted: m.replyTo == null
                              ? null
                              : messages
                                    .where((x) => x.id == m.replyTo)
                                    .firstOrNull,
                          showName: !sameRun,
                          votes: pollVotes[m.id] ?? const [],
                          myVote: pollVotes[m.id]
                              ?.where((v) => v.userId == user?.id)
                              .firstOrNull
                              ?.option,
                          onVote: m.pollQuestion.isEmpty
                              ? null
                              : (i) => vote(m, i),
                          onLongPress: () => showReactions(m),
                          onPlay: playVoice,
                          voiceRate: voiceRate,
                          onRate: cycleVoiceRate,
                        );
                      },
                    ),
                  ],
                ),
              ),
            if (replyingTo != null)
              Container(
                margin: EdgeInsets.fromLTRB(10, 0, 10, 4),
                padding: EdgeInsets.fromLTRB(10, 6, 4, 6),
                decoration: BoxDecoration(
                  color: Color(0xFFE8F1FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border(left: BorderSide(color: _accent, width: 4)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${replyingTo!.senderName} (${_generateShortUserId(replyingTo!.senderId)})',
                            style: TextStyle(
                              color: _accent,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            replyingTo!.body.isNotEmpty
                                ? replyingTo!.body
                                : (replyingTo!.imageUrl.isNotEmpty
                                      ? tr(tr('صورة', 'Photo'), 'Photo')
                                      : tr(
                                          tr('رسالة صوتية', 'Message vocal'),
                                          'Message vocal',
                                        )),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: _muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: _muted),
                      onPressed: () => setState(() => replyingTo = null),
                    ),
                  ],
                ),
              ),
            if (locked && !isStaff)
              Container(
                width: double.infinity,
                margin: EdgeInsets.fromLTRB(12, 0, 12, 6),
                padding: EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Color(0xFFE8F1FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  tr(
                    tr(
                      'المجموعة مقفلة الآن. سيفتحها الأستاذ لتطرح أسئلتك.',
                      'Le groupe est fermé pour le moment. L’enseignant le rouvrira pour que tu poses tes questions.',
                    ),
                    'Le groupe est fermé pour le moment. L’enseignant le rouvrira pour que tu poses tes questions.',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: _muted),
                ),
              ),
            if (error.isNotEmpty)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                child: Text(
                  error,
                  style: TextStyle(fontSize: 11, color: Color(0xFFFF6B6B)),
                ),
              ),
            if (canPost && group != null)
              if (recording) recordingBar(),
            Padding(
              padding: EdgeInsets.fromLTRB(8, 4, 8, 22),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: Color(0xFFE6EBF2)),
                        borderRadius: BorderRadius.circular(26),
                      ),
                      child: Row(
                        children: [
                          Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(
                              Icons.sentiment_satisfied_alt_outlined,
                              color: _muted,
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              controller: input,
                              minLines: 1,
                              maxLines: 4,
                              onChanged: (_) => setState(() {}),
                              style: TextStyle(
                                color: chatLook.value.text,
                                fontSize: 15,
                              ),
                              cursorColor: _accent,
                              decoration: InputDecoration(
                                // The app theme fills inputs with white and
                                // draws a box: keep this one clear and flat.
                                filled: true,
                                fillColor: Colors.transparent,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                contentPadding: EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                hintMaxLines: 1,
                                hintText: tr(
                                  tr(
                                    'اكتب رسالة للمجموعة...',
                                    'Écris un message au groupe...',
                                  ),
                                  'Écris un message au groupe...',
                                ),
                                hintStyle: TextStyle(
                                  color: _muted,
                                  fontSize: 14,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                              ),
                            ),
                          ),
                          if (isStaff)
                            IconButton(
                              tooltip: tr(
                                tr('موضوع الحصة', 'Sujet de la séance'),
                                'Sujet de la séance',
                              ),
                              icon: Icon(
                                Icons.campaign_rounded,
                                color: topicMode ? Color(0xFF2563EB) : _muted,
                              ),
                              onPressed: sending
                                  ? null
                                  : () =>
                                        setState(() => topicMode = !topicMode),
                            ),
                          IconButton(
                            tooltip: tr(tr('إرفاق', 'Joindre'), 'Joindre'),
                            icon: Icon(
                              Icons.attach_file_rounded,
                              color: _muted,
                            ),
                            onPressed: sending ? null : pickAttachment,
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(width: 6),
                  GestureDetector(
                    onTap: sending
                        ? null
                        : (typing ? () => send() : toggleRecording),
                    child: CircleAvatar(
                      radius: 24,
                      // Recording shows a green button, as in the reference.
                      backgroundColor: recording ? Color(0xFF1F9D55) : _accent,
                      child: sending
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(
                              typing
                                  ? Icons.send_rounded
                                  : (recording
                                        ? Icons.stop_rounded
                                        : Icons.mic_rounded),
                              color: Colors.white,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.reactions,
    required this.onLongPress,
    required this.onPlay,
    this.voiceRate = 1,
    this.onRate,
    this.playingVoice,
    this.openedVoices = const {},
    this.onReply,
    this.quoted,
    this.showName = true,
    this.avatarName = '',
    this.avatarPhoto = '',
    this.votes = const [],
    this.myVote,
    this.onVote,
  });

  final EpsChatMessage message;
  final List<({String userId, int option})> votes;
  final int? myVote;
  final void Function(int option)? onVote;
  final bool mine;
  final List<EpsChatReaction> reactions;
  final EpsChatMessage? quoted;
  final bool showName;
  final String avatarName;
  final String avatarPhoto;
  final VoidCallback onLongPress;
  final void Function(String url) onPlay;
  // Playback speed of the voice note that is playing (1, 1.5 or 2).
  final double voiceRate;
  final VoidCallback? onRate;
  final String? playingVoice;
  final Set<String> openedVoices;
  // Answers this message (a reply shows the message it answers).
  final VoidCallback? onReply;

  // Readable on white and pale-blue bubbles (the old ones were for dark chats).
  static const _nameColors = [
    Color(0xFF1D4ED8),
    Color(0xFFB45309),
    Color(0xFFBE185D),
    Color(0xFF15803D),
  ];

  Color get nameColor =>
      _nameColors[message.senderName.hashCode.abs() % _nameColors.length];

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final r in reactions) {
      counts[r.emoji] = (counts[r.emoji] ?? 0) + 1;
    }
    final time = message.createdAt.toLocal();
    final now = DateTime.now();
    final isToday =
        time.year == now.year && time.month == now.month && time.day == now.day;
    final hm =
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    final timeText = isToday ? hm : '${time.day}/${time.month} $hm';
    return Align(
      alignment: mine
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine)
            SizedBox(
              width: 36,
              child: showName
                  ? _Avatar(
                      name: avatarName.isNotEmpty
                          ? avatarName
                          : message.senderName,
                      photo: avatarPhoto,
                      radius: 15,
                    )
                  : null,
            ),
          Flexible(
            child: GestureDetector(
              onLongPress: onLongPress,
              child: Column(
                crossAxisAlignment: mine
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  Container(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.78,
                    ),
                    margin: EdgeInsets.only(bottom: 6),
                    padding: EdgeInsets.fromLTRB(8, 6, 8, 6),
                    decoration: BoxDecoration(
                      color: mine ? _ChatStyle.outgoing : _ChatStyle.incoming,
                      borderRadius: BorderRadius.circular(18),
                      // A thin edge keeps pale bubbles apart from the light wall.
                      border: Border.all(color: Color(0xFFE6EBF2), width: 1),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (message.pollQuestion.isNotEmpty)
                          _PollBox(
                            question: message.pollQuestion,
                            options: message.pollOptions,
                            votes: votes,
                            myVote: myVote,
                            onVote: onVote,
                          ),
                        if (quoted != null)
                          Container(
                            width: double.infinity,
                            margin: EdgeInsets.only(bottom: 6),
                            padding: EdgeInsets.fromLTRB(8, 4, 8, 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(6),
                              border: Border(
                                left: BorderSide(
                                  color: Color(0xFF53BDEB),
                                  width: 3,
                                ),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${quoted!.senderName} (${_generateShortUserId(quoted!.senderId)})',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF1D4ED8),
                                  ),
                                ),
                                Text(
                                  quoted!.body.isNotEmpty
                                      ? quoted!.body
                                      : (quoted!.imageUrl.isNotEmpty
                                            ? tr(tr('صورة', 'Photo'), 'Photo')
                                            : tr(
                                                tr(
                                                  'رسالة صوتية',
                                                  'Message vocal',
                                                ),
                                                'Message vocal',
                                              )),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (!mine && showName && message.senderName.isNotEmpty)
                          Padding(
                            padding: EdgeInsets.only(bottom: 2),
                            child: Text(
                              '${message.senderName} (${_generateShortUserId(message.senderId)})',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: nameColor,
                              ),
                            ),
                          ),
                        if (message.audioUrl.isNotEmpty)
                          _VoiceRow(
                            seed: message.id,
                            seconds: message.audioSeconds,
                            playing: playingVoice == message.audioUrl,
                            opened: openedVoices.contains(message.audioUrl),
                            onPlay: () => onPlay(message.audioUrl),
                            onReply: onReply,
                            rate: voiceRate,
                            onRate: onRate,
                          ),
                        if (message.fileUrl.isNotEmpty)
                          GestureDetector(
                            onTap: () => launchUrl(
                              Uri.parse(message.fileUrl),
                              mode: LaunchMode.externalApplication,
                            ),
                            child: Container(
                              margin: EdgeInsets.only(bottom: 4),
                              padding: EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.insert_drive_file_rounded,
                                    color: _accent,
                                  ),
                                  SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      message.fileName.isEmpty
                                          ? tr(tr('ملف', 'Fichier'), 'Fichier')
                                          : message.fileName,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: chatLook.value.text,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (message.videoUrl.isNotEmpty)
                          _ChatVideoDownload(message: message),
                        if (message.imageUrl.isNotEmpty)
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
                                      minScale: 1,
                                      maxScale: 5,
                                      child: Image.network(
                                        message.imageUrl,
                                        fit: BoxFit.contain,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(7),
                              child: Image.network(
                                message.imageUrl,
                                fit: BoxFit.cover,
                                width: 230,
                                // A fixed height so the bubble does not jump when the image loads.
                                height: 230,
                              ),
                            ),
                          ),
                        if (message.body.isNotEmpty)
                          Padding(
                            padding: EdgeInsets.only(top: 3),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (message.isTopic)
                                  Text(
                                    tr(
                                      tr('موضوع الحصة', 'Sujet de la séance'),
                                      'Sujet de la séance',
                                    ),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF2563EB),
                                    ),
                                  ),
                                Text(
                                  message.body,
                                  style: TextStyle(
                                    fontSize: 16,
                                    height: 1.45,
                                    fontWeight: message.isTopic
                                        ? FontWeight.w800
                                        : FontWeight.w500,
                                    // Dark navy on the white/blue bubbles (was a near-white for dark chats).
                                    color: message.isTopic
                                        ? Color(0xFF2563EB)
                                        : chatLook.value.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: Text(
                            message.edited
                                ? tr(
                                    tr(
                                      'معدّلة • $timeText',
                                      'Modifié • $timeText',
                                    ),
                                    'Modifié • $timeText',
                                  )
                                : timeText,
                            style: TextStyle(
                              fontSize: 11,
                              color: mine
                                  ? chatLook.value.text.withValues(alpha: 0.7)
                                  : _muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (counts.isNotEmpty)
                    Container(
                      margin: EdgeInsets.only(bottom: 8, top: 2),
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: _ChatStyle.bar,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        counts.entries
                            .map(
                              (e) =>
                                  e.value > 1 ? '${e.key} ${e.value}' : e.key,
                            )
                            .join('  '),
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A person's photo, or the first letter of the name when there is no photo.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.photo, this.radius = 16});

  final String name;
  final String photo;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final code = animatedAvatarCodeOf(photo);
    if (code != null) {
      return ClipOval(
        child: AnimatedStudentAvatar(code: code, size: radius * 2),
      );
    }
    final letter = name.trim().isEmpty ? '?' : name.trim().characters.first;
    return CircleAvatar(
      radius: radius,
      backgroundColor: Color(0xFF2563EB),
      backgroundImage: photo.isNotEmpty ? NetworkImage(photo) : null,
      child: photo.isEmpty
          ? Text(
              letter,
              style: TextStyle(
                color: Colors.white,
                fontSize: radius * 0.9,
                fontWeight: FontWeight.w900,
              ),
            )
          : null,
    );
  }
}

/// A line with the day of the messages below it ("اليوم", "أمس", or the date).
class _DaySeparator extends StatelessWidget {
  const _DaySeparator({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(day).inDays;
    final label = diff == 0
        ? tr(tr('اليوم', 'Aujourd’hui'), 'Aujourd’hui')
        : diff == 1
        ? tr(tr('أمس', 'Hier'), 'Hier')
        : '${day.day}/${day.month}/${day.year}';
    return Center(
      child: Container(
        margin: EdgeInsets.symmetric(vertical: 8),
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: _ChatStyle.bar,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
        ),
      ),
    );
  }
}

/// One action in the attachment sheet.
class _AttachOption {
  const _AttachOption({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
}

/// dd/mm/yyyy, for the event line.
String _chatDateLabel(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Searchable list of the phone's contacts (only those with a number).
class _ContactPickerSheet extends StatefulWidget {
  const _ContactPickerSheet({required this.contacts});

  final List<fc.Contact> contacts;

  @override
  State<_ContactPickerSheet> createState() => _ContactPickerSheetState();
}

class _ContactPickerSheetState extends State<_ContactPickerSheet> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final q = query.trim().toLowerCase();
    final list = widget.contacts
        .where((c) => (c.displayName ?? '').toLowerCase().contains(q))
        .toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.all(12),
              child: TextField(
                onChanged: (v) => setState(() => query = v),
                decoration: InputDecoration(
                  hintText: tr('ابحث عن جهة اتصال', 'Chercher un contact'),
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final c = list[i];
                  final name = c.displayName ?? '';
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Color(0xFFE8F1FF),
                      child: Text(
                        name.isEmpty ? '?' : name.substring(0, 1),
                        style: TextStyle(
                          color: Color(0xFF1769FF),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    title: Text(name),
                    subtitle: Text(c.phones.first.number),
                    onTap: () => Navigator.pop(context, c),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The recent photos from the phone's gallery; a tap sends one.
class _RecentMediaStrip extends StatefulWidget {
  const _RecentMediaStrip({required this.onPick});

  final void Function(Uint8List bytes, String name) onPick;

  @override
  State<_RecentMediaStrip> createState() => _RecentMediaStripState();
}

class _RecentMediaStripState extends State<_RecentMediaStrip> {
  List<pm.AssetEntity> assets = [];
  // Small thumbnails, loaded once with the list.
  List<Uint8List?> thumbs = [];
  bool loaded = false;
  bool denied = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (kIsWeb) return;
    try {
      final state = await pm.PhotoManager.requestPermissionExtend();
      if (!state.isAuth) {
        if (mounted)
          setState(() {
            denied = true;
            loaded = true;
          });
        return;
      }
      final paths = await pm.PhotoManager.getAssetPathList(
        onlyAll: true,
        type: pm.RequestType.image,
      );
      final list = paths.isEmpty
          ? <pm.AssetEntity>[]
          : await paths.first.getAssetListPaged(page: 0, size: 12);
      final loadedThumbs = await Future.wait(
        list.map((a) => a.thumbnailDataWithSize(pm.ThumbnailSize.square(200))),
      );
      if (mounted) {
        setState(() {
          assets = list;
          thumbs = loadedThumbs;
          denied = false;
          loaded = true;
        });
      }
    } on Object catch (_) {
      if (mounted)
        setState(() {
          denied = true;
          loaded = true;
        });
    }
  }

  Future<void> pick(pm.AssetEntity asset) async {
    final bytes = await asset.originBytes;
    if (bytes == null) return;
    widget.onPick(bytes, asset.title ?? 'photo.jpg');
  }

  @override
  Widget build(BuildContext context) {
    final text = chatLook.value.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.photo_library_rounded,
              color: Color(0xFF2563EB),
              size: 20,
            ),
            SizedBox(width: 8),
            Text(
              tr('الصور', 'Photos récentes'),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: text,
              ),
            ),
          ],
        ),
        SizedBox(height: 10),
        if (!loaded)
          SizedBox(
            height: 96,
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (denied)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => pm.PhotoManager.openSetting(),
              child: Text(
                tr('السماح بالوصول إلى الصور', 'Autoriser l’accès aux photos'),
              ),
            ),
          )
        else if (assets.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text(
              tr('لا توجد صور في الجهاز', 'Aucune photo sur le téléphone'),
              style: TextStyle(fontSize: 12, color: Color(0xFF8794A8)),
            ),
          )
        else
          SizedBox(
            height: 96,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: assets.length,
              separatorBuilder: (context, index) => SizedBox(width: 6),
              itemBuilder: (context, i) => GestureDetector(
                onTap: () => pick(assets[i]),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 96,
                    height: 96,
                    child: thumbs[i] == null
                        ? ColoredBox(color: Color(0xFFE6EBF2))
                        : Image.memory(
                            thumbs[i]!,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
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

/// Colours of the chat screen, shared by the bubbles.
class _ChatStyle {
  static Color get incoming => chatLook.value.incoming;
  static Color get outgoing => chatLook.value.outgoing;
  static Color get bar => chatLook.value.bar;
}

Color get _wall => chatLook.value.wall;
Color get _bar => chatLook.value.bar;
Color get _accent => chatLook.value.accent;
Color get _muted => chatLook.value.muted;

/// A voice note row: play button, a waveform, and the length.
class _VoiceRow extends StatelessWidget {
  const _VoiceRow({
    required this.seed,
    required this.seconds,
    required this.playing,
    required this.opened,
    required this.onPlay,
    this.onReply,
    this.rate = 1,
    this.onRate,
  });

  final VoidCallback? onReply;
  // Playback speed, shown as a chip while this note plays.
  final double rate;
  final VoidCallback? onRate;

  final String seed;
  final int seconds;
  // True while this note is playing.
  final bool playing;
  // True once the student has opened (played) this note.
  final bool opened;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onPlay,
          child: CircleAvatar(
            radius: 19,
            backgroundColor: playing
                ? Color(0xFF2563EB)
                : (opened ? Color(0xFF94A3B8) : Color(0xFF2563EB)),
            child: Icon(
              playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: Colors.white,
            ),
          ),
        ),
        SizedBox(width: 6),
        CustomPaint(size: Size(130, 28), painter: _WavePainter(seed)),
        SizedBox(width: 6),
        Text(
          '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
          style: TextStyle(fontSize: 11, color: Color(0xFF8794A8)),
        ),
        if (playing && onRate != null) ...[
          SizedBox(width: 6),
          GestureDetector(
            onTap: onRate,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Color(0xFFE8F1FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                rate == 1.5 ? '1.5x' : (rate == 2 ? '2x' : '1x'),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1769FF),
                ),
              ),
            ),
          ),
        ],
        if (onReply != null)
          IconButton(
            tooltip: tr(
              tr('رد على الرسالة الصوتية', 'Répondre au message vocal'),
              'Répondre au message vocal',
            ),
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.reply_rounded, size: 20, color: Color(0xFF64748B)),
            onPressed: onReply,
          ),
        if (opened) ...[
          SizedBox(width: 6),
          Text(
            playing
                ? tr(tr('يُشغَّل', 'En lecture'), 'En lecture')
                : tr(tr('تم الفتح', 'Écouté'), 'Écouté'),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: playing ? Color(0xFF2563EB) : Color(0xFF64748B),
            ),
          ),
        ],
      ],
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.seed);

  final String seed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Color(0xFF2563EB)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.4;
    final bars = 28;
    final step = size.width / bars;
    // A stable pattern per message, so the bars do not change on rebuild.
    var h = seed.hashCode;
    for (var i = 0; i < bars; i++) {
      h = (h * 1103515245 + 12345) & 0x7fffffff;
      final level = 0.25 + (h % 70) / 100;
      final x = i * step + step / 2;
      canvas.drawLine(
        Offset(x, size.height / 2 - size.height * level / 2),
        Offset(x, size.height / 2 + size.height * level / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) => old.seed != seed;
}

/// Plays a chat video in a dialog.
class _VideoDialog extends StatefulWidget {
  const _VideoDialog({required this.url, this.localPath});

  final String url;
  // A saved copy on the phone, played without internet.
  final String? localPath;

  @override
  State<_VideoDialog> createState() => _VideoDialogState();
}

class _VideoDialogState extends State<_VideoDialog> {
  late final VideoPlayerController controller =
      (widget.localPath != null
            ? VideoPlayerController.file(File(widget.localPath!))
            : VideoPlayerController.networkUrl(Uri.parse(widget.url)))
        ..initialize().then((_) {
          if (mounted) setState(() {});
          controller.play();
        });

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: AspectRatio(
        aspectRatio: controller.value.isInitialized
            ? controller.value.aspectRatio
            : 16 / 9,
        child: controller.value.isInitialized
            ? GestureDetector(
                onTap: () => setState(() {
                  controller.value.isPlaying
                      ? controller.pause()
                      : controller.play();
                }),
                child: VideoPlayer(controller),
              )
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

/// The votes of each poll, grouped by the poll's message id.
Map<String, List<({String userId, int option})>> groupPollVotes(
  List<({String messageId, String userId, int option})> rows,
) {
  final out = <String, List<({String userId, int option})>>{};
  for (final r in rows) {
    (out[r.messageId] ??= []).add((userId: r.userId, option: r.option));
  }
  return out;
}

/// The group's logo: the subject's name (in French when given) on a colored tile.
class _GroupLogo extends StatelessWidget {
  const _GroupLogo({required this.name, required this.color});

  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      padding: EdgeInsets.all(4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, Color.lerp(color, Colors.black, 0.3)!],
        ),
        borderRadius: BorderRadius.circular(13),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.35),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: 80,
          child: Text(
            name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w900,
              height: 1.05,
            ),
          ),
        ),
      ),
    );
  }
}

/// A poll inside a bubble: the question, each option with its share, and the
/// tap to vote.
class _PollBox extends StatelessWidget {
  const _PollBox({
    required this.question,
    required this.options,
    required this.votes,
    required this.myVote,
    required this.onVote,
  });

  final String question;
  final List<String> options;
  final List<({String userId, int option})> votes;
  final int? myVote;
  final void Function(int option)? onVote;

  @override
  Widget build(BuildContext context) {
    final look = chatLook.value;
    final total = votes.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.poll_rounded, size: 16, color: Color(0xFF53BDEB)),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                question,
                style: TextStyle(
                  color: look.text,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: 8),
        for (var i = 0; i < options.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onVote == null ? null : () => onVote!(i),
              child: Container(
                padding: EdgeInsets.fromLTRB(10, 8, 10, 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: myVote == i ? Color(0xFF53BDEB) : Colors.white24,
                  ),
                ),
                child: Builder(
                  builder: (_) {
                    final count = votes.where((v) => v.option == i).length;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                options[i],
                                style: TextStyle(
                                  color: look.text,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Text(
                              '$count',
                              style: TextStyle(
                                color: look.muted,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            minHeight: 5,
                            value: total == 0 ? 0 : count / total,
                            backgroundColor: Colors.white12,
                            color: Color(0xFF53BDEB),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        Text(
          tr(tr('$total صوت', '$total voix'), '$total voix'),
          style: TextStyle(color: look.muted, fontSize: 11),
        ),
      ],
    );
  }
}

/// The sound level line: the newest level on the right, paused in grey.
class _LevelPainter extends CustomPainter {
  _LevelPainter(this.levels, this.paused);

  final List<double> levels;
  final bool paused;

  @override
  void paint(Canvas canvas, Size size) {
    final n = levels.length;
    if (n == 0) return;
    final paint = Paint()
      ..color = paused ? Colors.white38 : Colors.white
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3;
    final step = size.width / 36;
    for (var i = 0; i < n; i++) {
      final x = size.width - (n - 1 - i) * step - 2;
      final h = (4 + levels[i] * size.height).clamp(4.0, size.height);
      canvas.drawLine(
        Offset(x, size.height / 2 - h / 2),
        Offset(x, size.height / 2 + h / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LevelPainter old) => true;
}

/// A video being uploaded, with how much of it has been sent.
class _PendingVideo {
  _PendingVideo({required this.name, required this.total});

  final String name;
  final int total;
  int sent = 0;
  String error = '';
}

/// The uploading video, shown in the chat as an outgoing message.
class _PendingVideoBubble extends StatelessWidget {
  const _PendingVideoBubble({required this.pending, required this.onDismiss});

  final _PendingVideo pending;
  final VoidCallback onDismiss;

  static String mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final fraction = pending.total == 0
        ? 0.0
        : (pending.sent / pending.total).clamp(0.0, 1.0);
    final percent = (fraction * 100).round();
    final failed = pending.error.isNotEmpty;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: GestureDetector(
        onTap: failed ? onDismiss : null,
        child: Container(
          margin: EdgeInsets.only(bottom: 8, left: 40),
          padding: EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: chatLook.value.outgoing,
            borderRadius: BorderRadius.circular(12),
          ),
          child: failed
              ? Text(
                  tr(
                    '${pending.error}\nاضغط للإغلاق',
                    '${pending.error}\nAppuie pour fermer',
                  ),
                  style: TextStyle(color: chatLook.value.text, fontSize: 12),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 42,
                      height: 42,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CircularProgressIndicator(
                            value: fraction,
                            strokeWidth: 4,
                            color: chatLook.value.text,
                            backgroundColor: Colors.white24,
                          ),
                          Text(
                            '$percent%',
                            style: TextStyle(
                              color: chatLook.value.text,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr(
                            tr(
                              'جاري إرسال الفيديو',
                              'Envoi de la vidéo en cours',
                            ),
                            'Envoi de la vidéo en cours',
                          ),
                          style: TextStyle(
                            color: chatLook.value.text,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          tr(
                            tr(
                              '${mb(pending.sent)} / ${mb(pending.total)} ميغابايت',
                              '${mb(pending.sent)} / ${mb(pending.total)} Mo',
                            ),
                            '${mb(pending.sent)} / ${mb(pending.total)} Mo',
                          ),
                          style: TextStyle(
                            color: chatLook.value.muted,
                            fontSize: 11,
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
}

/// Joins two lists of messages without duplicates, oldest first.
List<EpsChatMessage> mergeMessages(
  List<EpsChatMessage> current,
  List<EpsChatMessage> incoming,
) {
  final byId = <String, EpsChatMessage>{
    for (final m in current) m.id: m,
    for (final m in incoming) m.id: m,
  };
  return byId.values.toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
}

/// A chat video with a download button: it plays later without internet.
class _ChatVideoDownload extends StatefulWidget {
  const _ChatVideoDownload({required this.message});

  final EpsChatMessage message;

  @override
  State<_ChatVideoDownload> createState() => _ChatVideoDownloadState();
}

class _ChatVideoDownloadState extends State<_ChatVideoDownload> {
  String get key => 'chat_${widget.message.id}';
  String? localPath;
  bool busy = false;
  double progress = 0;

  @override
  void initState() {
    super.initState();
    VideoDownloads.localPathFor(key).then((p) {
      if (mounted) setState(() => localPath = p);
    });
  }

  Future<void> download() async {
    final learn = LearnScope.read(context);
    final groupId = widget.message.groupId;
    final subjectId =
        learn.chatGroups.where((g) => g.id == groupId).firstOrNull?.subjectId ??
        '';
    // The group's access end date (null for staff or no end date).
    final sub = learn.groupSubs
        .where((g) => g.groupId == groupId && g.isActive)
        .firstOrNull;
    setState(() {
      busy = true;
      progress = 0;
    });
    try {
      await VideoDownloads.download(
        key,
        widget.message.videoUrl,
        subjectId: subjectId,
        validUntil: sub?.expiresAt,
        kind: 'chat',
        onProgress: (p) {
          if (mounted) setState(() => progress = p);
        },
      );
      localPath = await VideoDownloads.localPathFor(key);
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                tr('تعذر تحميل الفيديو', 'Impossible de charger la vidéo'),
                'Impossible de charger la vidéo',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final video = GestureDetector(
      onTap: () => showDialog<void>(
        context: context,
        builder: (c) =>
            _VideoDialog(url: widget.message.videoUrl, localPath: localPath),
      ),
      child: Container(
        width: 220,
        height: 130,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(7),
        ),
        child: const Icon(
          Icons.play_circle_fill_rounded,
          color: Colors.white,
          size: 52,
        ),
      ),
    );
    final trailing = busy
        ? SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              value: progress > 0 ? progress : null,
            ),
          )
        : IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: localPath != null
                ? tr(
                    tr(
                      'محمّل للمشاهدة بدون إنترنت',
                      'Téléchargée pour regarder hors connexion',
                    ),
                    'Téléchargée pour regarder hors connexion',
                  )
                : tr(tr('تحميل', 'Télécharger'), 'Télécharger'),
            onPressed: localPath != null ? null : download,
            icon: Icon(
              localPath != null
                  ? Icons.download_done_rounded
                  : Icons.download_rounded,
              color: localPath != null ? Color(0xFF1E9E63) : _accent,
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        video,
        Row(mainAxisSize: MainAxisSize.min, children: [trailing]),
      ],
    );
  }
}

/// The chat background: light Epsilon blue with faint math symbols.
class _ChatWallPainter extends CustomPainter {
  const _ChatWallPainter();

  static const _symbols = [
    'ε',
    '∑',
    'π',
    '√',
    '∫',
    '÷',
    'Δ',
    '∞',
    'x²',
    '≈',
    'α',
    '%',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFEAF2FF),
    );
    const step = 64.0;
    var n = 0;
    for (var y = 18.0; y < size.height + step; y += step) {
      final row = (y / step).floor();
      for (
        var x = (row.isOdd ? step / 2 : 0) + 14.0;
        x < size.width + step;
        x += step
      ) {
        final symbol = _symbols[n % _symbols.length];
        n += 7;
        final tp = TextPainter(
          text: TextSpan(
            text: symbol,
            style: const TextStyle(
              color: Color(0x241769FF),
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(((n % 5) - 2) * 0.12);
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ChatWallPainter oldDelegate) => false;
}
