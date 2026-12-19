part of '../main.dart';

/// A file the student downloaded from a website opened inside the app (for
/// example a registration form from the university results site). Files are
/// kept in the app's own storage on the phone, listed in the downloads log.
class AppDownload {
  const AppDownload({
    required this.name,
    required this.path,
    required this.mime,
    required this.size,
    required this.savedAt,
    required this.source,
    this.remoteUrl = '',
  });

  factory AppDownload.fromJson(Map<String, dynamic> j) => AppDownload(
    name: '${j['name'] ?? ''}',
    path: '${j['path'] ?? ''}',
    mime: '${j['mime'] ?? ''}',
    size: (j['size'] as num?)?.toInt() ?? 0,
    savedAt:
        DateTime.tryParse('${j['savedAt'] ?? ''}')?.toLocal() ?? DateTime.now(),
    source: '${j['source'] ?? ''}',
    remoteUrl: '${j['remoteUrl'] ?? ''}',
  );

  final String name;
  final String path;
  final String mime;
  final int size;
  final DateTime savedAt;
  final String source;

  /// Where the file came from, for lesson files saved for offline use.
  final String remoteUrl;

  bool get isImage => mime.startsWith('image/');
  bool get isPdf => mime.contains('pdf') || name.toLowerCase().endsWith('.pdf');

  Map<String, dynamic> toJson() => {
    'name': name,
    'path': path,
    'mime': mime,
    'size': size,
    'savedAt': savedAt.toUtc().toIso8601String(),
    'source': source,
    'remoteUrl': remoteUrl,
  };
}

/// The downloads log, stored on the phone only.
class AppDownloads {
  static const _key = 'eps_app_downloads';

  static Future<List<AppDownload>> all() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return [];
      final list = jsonDecode(raw);
      if (list is! List) return [];
      final items = [
        for (final e in list)
          if (e is Map) AppDownload.fromJson(Map<String, dynamic>.from(e)),
      ];
      // Drop entries whose file is gone.
      return [
        for (final d in items)
          if (File(d.path).existsSync()) d,
      ];
    } on Object {
      return [];
    }
  }

  static Future<void> _write(List<AppDownload> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode([for (final d in items) d.toJson()]),
    );
  }

  static String _extFor(String mime) {
    final m = mime.toLowerCase();
    if (m.contains('pdf')) return 'pdf';
    if (m.contains('png')) return 'png';
    if (m.contains('jpeg') || m.contains('jpg')) return 'jpg';
    if (m.contains('word')) return 'docx';
    if (m.contains('msword')) return 'doc';
    if (m.contains('sheet') || m.contains('excel')) return 'xlsx';
    if (m.contains('zip')) return 'zip';
    return 'bin';
  }

  /// Saves [bytes] in the app's storage and adds it to the log.
  static Future<AppDownload> save({
    required Uint8List bytes,
    required String name,
    required String mime,
    required String source,
    String remoteUrl = '',
  }) async {
    // The app's private folder: not the gallery, the Files app or shared
    // storage, so the files can only be used inside Epsilon.
    final docs = await getApplicationSupportDirectory();
    final dir = Directory('${docs.path}/downloads');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    var clean = name.replaceAll(RegExp(r'[\\/:*?"<>|\r\n]+'), '_').trim();
    if (clean.isEmpty) clean = 'document';
    if (!clean.contains('.')) clean = '$clean.${_extFor(mime)}';
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final file = File('${dir.path}/${stamp}_$clean');
    await file.writeAsBytes(bytes, flush: true);
    final item = AppDownload(
      name: clean,
      path: file.path,
      mime: mime,
      size: bytes.length,
      savedAt: DateTime.now(),
      source: source,
      remoteUrl: remoteUrl,
    );
    final items = await all();
    await _write([
      item,
      for (final d in items)
        if (remoteUrl.isEmpty || d.remoteUrl != remoteUrl) d,
    ]);
    return item;
  }

  /// The saved copy of a lesson file, if the student downloaded it.
  static Future<AppDownload?> localFor(String url) async {
    if (url.trim().isEmpty) return null;
    final items = await all();
    return items.where((d) => d.remoteUrl == url).firstOrNull;
  }

  /// Downloads a lesson file (Résumés, Exercices...) for offline use.
  static Future<AppDownload> saveFromUrl({
    required String url,
    required String name,
    required String source,
  }) async {
    final res = await http
        .get(Uri.parse(url))
        .timeout(const Duration(minutes: 3));
    if (res.statusCode != 200) {
      throw HttpException('HTTP ${res.statusCode}', uri: Uri.parse(url));
    }
    final mime =
        (res.headers['content-type'] ?? '').split(';').first.trim().isNotEmpty
        ? (res.headers['content-type'] ?? '').split(';').first.trim()
        : (isImageFileUrl(url) ? 'image/jpeg' : 'application/pdf');
    var ext = Uri.parse(url).path.split('.').last.toLowerCase();
    if (ext.length > 4 || ext.isEmpty) ext = _extFor(mime);
    return save(
      bytes: res.bodyBytes,
      name: '$name.$ext',
      mime: mime,
      source: source,
      remoteUrl: url,
    );
  }

  static Future<void> remove(AppDownload item) async {
    try {
      final f = File(item.path);
      if (f.existsSync()) await f.delete();
    } on Object {
      // Already gone.
    }
    final items = await all();
    await _write([
      for (final d in items)
        if (d.path != item.path) d,
    ]);
  }
}

/// Opens a downloaded file inside the app only (images and PDFs). Files are
/// never handed to other apps.
Future<void> openAppDownload(BuildContext context, AppDownload d) async {
  pushPage(context, _LocalFileViewer(download: d));
}

class _LocalFileViewer extends StatefulWidget {
  const _LocalFileViewer({required this.download});

  final AppDownload download;

  @override
  State<_LocalFileViewer> createState() => _LocalFileViewerState();
}

class _LocalFileViewerState extends State<_LocalFileViewer> {
  static const secureChannel = MethodChannel('epsilon/secure_window');
  pdfx.PdfControllerPinch? pdf;

  AppDownload get d => widget.download;

  @override
  void initState() {
    super.initState();
    // Same protection as lesson content: no screenshots on Android.
    secureChannel.invokeMethod<void>('enable').catchError((Object _) {});
    if (d.isPdf) {
      pdf = pdfx.PdfControllerPinch(
        document: pdfx.PdfDocument.openFile(d.path),
      );
    }
  }

  @override
  void dispose() {
    pdf?.dispose();
    secureChannel.invokeMethod<void>('disable').catchError((Object _) {});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (d.isImage) {
      body = InteractiveViewer(
        maxScale: 6,
        child: Center(child: Image.file(File(d.path))),
      );
    } else if (pdf != null) {
      body = pdfx.PdfViewPinch(
        controller: pdf!,
        builders: pdfx.PdfViewPinchBuilders<pdfx.DefaultBuilderOptions>(
          options: const pdfx.DefaultBuilderOptions(),
          documentLoaderBuilder: (_) =>
              const Center(child: CircularProgressIndicator()),
          pageLoaderBuilder: (_) =>
              const Center(child: CircularProgressIndicator()),
          errorBuilder: (_, _) => const Center(
            child: Text(
              'تعذر عرض الملف',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ),
      );
    } else {
      body = const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'هذا النوع من الملفات لا يمكن عرضه داخل التطبيق.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: const Color(0xFF1F2937),
      appBar: AppBar(
        backgroundColor: const Color(0xFF111827),
        foregroundColor: Colors.white,
        title: Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: StudentWatermark(child: body),
    );
  }
}

String _sizeText(int bytes) => bytes >= 1024 * 1024
    ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
    : '${(bytes / 1024).ceil()} KB';

String _dateText(DateTime d) =>
    '${d.year}/${d.month.toString().padLeft(2, '0')}/'
    '${d.day.toString().padLeft(2, '0')}';

Future<bool> _confirmDelete(BuildContext context, String name) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف من التنزيلات'),
        content: Text('هل تريد حذف "$name" من هاتفك؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Eps.red),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    ) ==
    true;

/// Plays a downloaded lesson video from the phone, with no internet.
class _OfflineVideoPage extends StatelessWidget {
  const _OfflineVideoPage({required this.title, required this.path});

  final String title;
  final String path;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: StudentWatermark(
        child: NativeVideoPlayer(url: '', localPath: path),
      ),
    );
  }
}

/// The downloads section: lesson videos and files saved on the phone, to
/// use without internet. Everything stays in the app's own storage.
class DownloadsLogPage extends StatefulWidget {
  const DownloadsLogPage({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<DownloadsLogPage> createState() => _DownloadsLogPageState();
}

class _DownloadsLogPageState extends State<DownloadsLogPage> {
  List<Map<String, dynamic>>? videos;
  List<AppDownload>? files;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    final v = await VideoDownloads.entries();
    final f = await AppDownloads.all();
    if (mounted) {
      setState(() {
        videos = v;
        files = f;
      });
    }
  }

  String videoTitle(Map<String, dynamic> e) {
    final saved = '${e['title'] ?? ''}'.trim();
    if (saved.isNotEmpty) return saved;
    final id = '${e['id']}';
    final lesson = LearnScope.read(
      context,
    ).lessons.where((l) => l.id == id).firstOrNull;
    return lesson?.title ?? 'فيديو';
  }

  Widget tile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onOpen,
    required VoidCallback onDelete,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onOpen,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Eps.line),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Eps.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 9, color: Eps.muted),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'حذف',
                icon: const Icon(Icons.delete_outline_rounded, color: Eps.red),
                onPressed: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget empty(String text) => ListView(
    children: [
      Padding(
        padding: const EdgeInsets.all(28),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11, color: Eps.muted, height: 1.8),
        ),
      ),
    ],
  );

  Widget videosTab() {
    final list = videos;
    if (list == null) return const Center(child: CircularProgressIndicator());
    if (list.isEmpty) {
      return empty(
        'لا توجد فيديوهات محمّلة.\nافتح أي درس واضغط "تنزيل الفيديو" لتشاهده بدون إنترنت.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final e = list[i];
        final title = videoTitle(e);
        final until = DateTime.tryParse('${e['validUntil'] ?? ''}');
        return tile(
          icon: Icons.play_circle_fill_rounded,
          color: Eps.blue,
          title: title,
          subtitle: [
            _sizeText((e['size'] as num?)?.toInt() ?? 0),
            if (until != null) 'متاح حتى ${_dateText(until.toLocal())}',
          ].join(' • '),
          onOpen: () => pushPage(
            context,
            _OfflineVideoPage(title: title, path: '${e['path']}'),
          ),
          onDelete: () async {
            if (await _confirmDelete(context, title)) {
              await VideoDownloads.remove('${e['id']}');
              await reload();
            }
          },
        );
      },
    );
  }

  Widget filesTab() {
    final list = files;
    if (list == null) return const Center(child: CircularProgressIndicator());
    if (list.isEmpty) {
      return empty(
        'لا توجد ملفات محمّلة.\nنزّل ملخص الدرس أو التمارين من صفحة الدرس، أو الملفات من موقع نتائج الجامعة، وستجدها هنا.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final d = list[i];
        return tile(
          icon: d.isImage
              ? Icons.image_rounded
              : d.isPdf
              ? Icons.picture_as_pdf_rounded
              : Icons.insert_drive_file_rounded,
          color: Eps.red,
          title: d.name,
          subtitle: [
            if (d.source.isNotEmpty) d.source,
            _sizeText(d.size),
            _dateText(d.savedAt),
          ].join(' • '),
          onOpen: () => openAppDownload(context, d),
          onDelete: () async {
            if (await _confirmDelete(context, d.name)) {
              await AppDownloads.remove(d);
              await reload();
            }
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: widget.initialTab,
      child: Scaffold(
        backgroundColor: Eps.bg,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: EpsPageHeader(
                  title: 'التنزيلات',
                  onBack: () => Navigator.of(context).maybePop(),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(18, 0, 18, 6),
                child: Text(
                  'محفوظة داخل التطبيق على هاتفك، وتعمل بدون إنترنت.',
                  style: TextStyle(fontSize: 10, color: Eps.muted),
                ),
              ),
              TabBar(
                labelColor: Eps.blue,
                unselectedLabelColor: Eps.muted,
                indicatorColor: Eps.blue,
                tabs: [
                  Tab(text: 'الفيديوهات (${videos?.length ?? 0})'),
                  Tab(text: 'الملفات (${files?.length ?? 0})'),
                ],
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: reload,
                  child: TabBarView(children: [videosTab(), filesTab()]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Under the lesson video: save the video, the Résumés and the Exercices on
/// the phone to use them without internet.
class LessonOfflineBar extends StatefulWidget {
  const LessonOfflineBar({required this.lesson, super.key});

  final EpsLesson lesson;

  @override
  State<LessonOfflineBar> createState() => _LessonOfflineBarState();
}

class _LessonOfflineBarState extends State<LessonOfflineBar> {
  bool videoSaved = false;
  bool resumeSaved = false;
  bool exercisesSaved = false;
  double? videoProgress;
  String busyFile = '';

  EpsLesson get lesson => widget.lesson;

  String get resumeUrl => LearnScope.read(context).resumeUrlFor(lesson);
  String get exercisesUrl => LearnScope.read(context).exercisesUrlFor(lesson);

  bool get videoDownloadable {
    final u = lesson.url.trim();
    return u.isNotEmpty &&
        isDirectVideoUrl(u) &&
        !Uri.parse(u).path.toLowerCase().endsWith('.m3u8');
  }

  @override
  void initState() {
    super.initState();
    check();
  }

  Future<void> check() async {
    final v = await VideoDownloads.localPathFor(lesson.id);
    final r = await AppDownloads.localFor(resumeUrl);
    final x = await AppDownloads.localFor(exercisesUrl);
    // Get the lesson files ready so they open instantly.
    if (r == null) PdfCache.prefetch(resumeUrl);
    if (x == null) PdfCache.prefetch(exercisesUrl);
    if (!mounted) return;
    setState(() {
      videoSaved = v != null;
      resumeSaved = r != null;
      exercisesSaved = x != null;
    });
  }

  void say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> downloadVideo() async {
    if (videoSaved || videoProgress != null) return;
    final learn = LearnScope.read(context);
    setState(() => videoProgress = 0);
    try {
      await VideoDownloads.download(
        lesson.id,
        lesson.url,
        subjectId: lesson.subjectId,
        validUntil: learn.videoAccessUntil(lesson.subjectId),
        title: lesson.title,
        onProgress: (p) {
          if (mounted) setState(() => videoProgress = p);
        },
      );
      if (mounted) setState(() => videoSaved = true);
      say('تم تنزيل الفيديو. تجده في التنزيلات.');
    } on Object {
      say('تعذر تنزيل الفيديو. تحقق من الإنترنت وأعد المحاولة.');
    } finally {
      if (mounted) setState(() => videoProgress = null);
    }
  }

  Future<void> downloadFile(String kind, String url) async {
    if (busyFile.isNotEmpty) return;
    if (url.trim().isEmpty) {
      say('لم يُرفع هذا الملف بعد.');
      return;
    }
    setState(() => busyFile = kind);
    try {
      await AppDownloads.saveFromUrl(
        url: url,
        name: '${lesson.title} - $kind',
        source: lesson.title,
      );
      await check();
      say('تم تنزيل $kind. تجده في التنزيلات.');
    } on Object {
      say('تعذر تنزيل الملف. تحقق من الإنترنت وأعد المحاولة.');
    } finally {
      if (mounted) setState(() => busyFile = '');
    }
  }

  Widget chip({
    required String label,
    required bool saved,
    required bool busy,
    double? progress,
    required VoidCallback? onTap,
  }) {
    final color = saved ? Eps.green : Eps.blue;
    return Expanded(
      child: Material(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: saved
              ? () => pushPage(context, const DownloadsLogPage())
              : onTap,
          child: SizedBox(
            height: 38,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy)
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      value: progress,
                    ),
                  )
                else
                  Icon(
                    saved
                        ? Icons.download_done_rounded
                        : Icons.download_rounded,
                    size: 15,
                    color: onTap == null && !saved ? Eps.muted : color,
                  ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    busy && progress != null
                        ? '${(progress * 100).round()}%'
                        : label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: onTap == null && !saved ? Eps.muted : color,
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

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Eps.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.offline_pin_rounded, size: 16, color: Eps.blue),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'تنزيل للاستخدام بدون إنترنت',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Eps.ink,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => pushPage(context, const DownloadsLogPage()),
                child: const Text('التنزيلات', style: TextStyle(fontSize: 10)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              chip(
                label: videoSaved ? 'الفيديو محمّل' : 'الفيديو',
                saved: videoSaved,
                busy: videoProgress != null,
                progress: videoProgress,
                onTap: videoDownloadable ? downloadVideo : null,
              ),
              const SizedBox(width: 6),
              chip(
                label: 'Résumés',
                saved: resumeSaved,
                busy: busyFile == 'Résumés',
                onTap: resumeUrl.isEmpty
                    ? null
                    : () => downloadFile('Résumés', resumeUrl),
              ),
              const SizedBox(width: 6),
              chip(
                label: 'Exercices',
                saved: exercisesSaved,
                busy: busyFile == 'Exercices',
                onTap: exercisesUrl.isEmpty
                    ? null
                    : () => downloadFile('Exercices', exercisesUrl),
              ),
            ],
          ),
          if (lesson.url.isNotEmpty && !videoDownloadable)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'هذا الفيديو من رابط خارجي ولا يمكن تنزيله.',
                style: TextStyle(fontSize: 9, color: Eps.muted),
              ),
            ),
        ],
      ),
    );
  }
}

/// Home card that opens the downloads section.
class DownloadsCard extends StatelessWidget {
  const DownloadsCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 9),
      child: FlatCard(
        onTap: () => pushPage(context, const DownloadsLogPage()),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Eps.blueSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.download_for_offline_rounded,
                color: Eps.blue,
                size: 21,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'التنزيلات',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Eps.ink,
                      height: 1.5,
                    ),
                  ),
                  Text(
                    'فيديوهات وملفات الدروس للمشاهدة بدون إنترنت',
                    style: TextStyle(
                      fontSize: 8,
                      color: Eps.muted,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_left_rounded, color: Eps.muted, size: 20),
          ],
        ),
      ),
    );
  }
}

/// A private cache of lesson PDFs on the phone. The first open downloads the
/// file once; every later open (and a prefetch from the lesson page) is
/// instant. Separate from the student's own download log.
class PdfCache {
  PdfCache._();

  static final Map<String, Future<File>> _inFlight = {};

  static String _key(String url) {
    // Stable across app runs, unlike String.hashCode.
    // Two 32-bit FNV-1a passes (safe on the web too) → 16 hex chars.
    var a = 0x811c9dc5, b = 0x01000193;
    for (final c in url.codeUnits) {
      a = ((a ^ c) * 0x01000193) & 0xffffffff;
      b = ((b ^ c) * 0x811c9dc5 + 7) & 0xffffffff;
    }
    return '${a.toRadixString(16)}${b.toRadixString(16)}${url.length}';
  }

  static Future<File> _file(String url) async {
    final dir = Directory(
      '${(await getApplicationSupportDirectory()).path}/pdf_cache',
    );
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return File('${dir.path}/${_key(url)}.pdf');
  }

  /// The cached copy, or null when the file has not been fetched yet.
  static Future<File?> cached(String url) async {
    final f = await _file(url);
    return f.existsSync() && f.lengthSync() > 0 ? f : null;
  }

  /// Returns the file on the phone, downloading it first if needed.
  static Future<File> fetch(
    String url, {
    void Function(double progress)? onProgress,
  }) async {
    final hit = await cached(url);
    if (hit != null) return hit;
    return _inFlight[url] ??= _download(
      url,
      onProgress,
    ).whenComplete(() => _inFlight.remove(url));
  }

  /// On the web the files stay in memory for this visit.
  static final Map<String, Uint8List> _memory = {};

  static Future<Uint8List> fetchBytes(
    String url, {
    void Function(double progress)? onProgress,
  }) async {
    final hit = _memory[url];
    if (hit != null) return hit;
    final client = http.Client();
    try {
      final res = await client
          .send(http.Request('GET', Uri.parse(url)))
          .timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw StateError('HTTP ${res.statusCode}');
      final total = res.contentLength ?? 0;
      final out = BytesBuilder(copy: false);
      await for (final chunk in res.stream.timeout(
        const Duration(seconds: 30),
      )) {
        out.add(chunk);
        if (total > 0) onProgress?.call(out.length / total);
        // Some servers keep the connection open after the last byte.
        if (total > 0 && out.length >= total) break;
      }
      final data = out.takeBytes();
      if (_memory.length > 12) _memory.remove(_memory.keys.first);
      return _memory[url] = data;
    } finally {
      client.close();
    }
  }

  /// Warms the cache in the background (lesson page → its files).
  static void prefetch(String url) {
    if (kIsWeb || url.trim().isEmpty || isImageFileUrl(url)) return;
    unawaited(fetch(url).then((_) {}, onError: (Object _) {}));
  }

  static Future<File> _download(
    String url,
    void Function(double)? onProgress,
  ) async {
    final target = await _file(url);
    final part = File('${target.path}.part');
    final client = http.Client();
    try {
      final res = await client
          .send(http.Request('GET', Uri.parse(url)))
          .timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) {
        throw StateError('HTTP ${res.statusCode}');
      }
      final total = res.contentLength ?? 0;
      var got = 0;
      final sink = part.openWrite();
      try {
        await for (final chunk in res.stream.timeout(
          const Duration(seconds: 30),
        )) {
          sink.add(chunk);
          got += chunk.length;
          if (total > 0) onProgress?.call(got / total);
          // Some servers keep the connection open after the last byte.
          if (total > 0 && got >= total) break;
        }
      } finally {
        await sink.close();
      }
      await part.rename(target.path);
      return target;
    } catch (_) {
      if (part.existsSync()) part.deleteSync();
      rethrow;
    } finally {
      client.close();
    }
  }
}

/// Shows a lesson PDF natively: downloads once with a progress bar, then
/// opens from the phone's cache.
class CachedPdfView extends StatefulWidget {
  const CachedPdfView({required this.url, super.key});

  final String url;

  @override
  State<CachedPdfView> createState() => _CachedPdfViewState();
}

class _CachedPdfViewState extends State<CachedPdfView> {
  pdfx.PdfControllerPinch? controller;
  double? progress;
  String error = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      error = '';
      progress = null;
    });
    try {
      if (kIsWeb) {
        final data = await PdfCache.fetchBytes(
          widget.url,
          onProgress: (p) {
            if (mounted) setState(() => progress = p);
          },
        );
        if (!mounted) return;
        setState(
          () => controller = pdfx.PdfControllerPinch(
            document: pdfx.PdfDocument.openData(data),
          ),
        );
        return;
      }
      final local = await AppDownloads.localFor(widget.url);
      final path =
          local?.path ??
          (await PdfCache.fetch(
            widget.url,
            onProgress: (p) {
              if (mounted) setState(() => progress = p);
            },
          )).path;
      if (!mounted) return;
      setState(
        () => controller = pdfx.PdfControllerPinch(
          document: pdfx.PdfDocument.openFile(path),
        ),
      );
    } on Object catch (e) {
      if (mounted) setState(() => error = friendlyApiError(e));
    }
  }

  @override
  void dispose() {
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (error.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off_rounded, size: 42, color: Eps.muted),
              const SizedBox(height: 10),
              const Text(
                'تعذر تحميل الملف. تحقق من الإنترنت.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Eps.ink, fontSize: 14),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );
    }
    if (c == null) {
      final p = progress;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.picture_as_pdf_rounded,
                size: 44,
                color: Eps.blue,
              ),
              const SizedBox(height: 14),
              LinearProgressIndicator(value: p),
              const SizedBox(height: 8),
              Text(
                p == null
                    ? 'جارٍ تجهيز الملف…'
                    : 'جارٍ التحميل ${(p * 100).round()}%',
                style: const TextStyle(color: Eps.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }
    return pdfx.PdfViewPinch(
      controller: c,
      padding: 8,
      backgroundDecoration: const BoxDecoration(color: Color(0xFFE9EDF3)),
      builders: pdfx.PdfViewPinchBuilders<pdfx.DefaultBuilderOptions>(
        options: const pdfx.DefaultBuilderOptions(),
        documentLoaderBuilder: (_) =>
            const Center(child: CircularProgressIndicator()),
        pageLoaderBuilder: (_) =>
            const Center(child: CircularProgressIndicator()),
        errorBuilder: (_, _) => const Center(
          child: Text('تعذر عرض الملف', style: TextStyle(color: Eps.ink)),
        ),
      ),
    );
  }
}
