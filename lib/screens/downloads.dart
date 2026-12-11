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
  });

  factory AppDownload.fromJson(Map<String, dynamic> j) => AppDownload(
    name: '${j['name'] ?? ''}',
    path: '${j['path'] ?? ''}',
    mime: '${j['mime'] ?? ''}',
    size: (j['size'] as num?)?.toInt() ?? 0,
    savedAt:
        DateTime.tryParse('${j['savedAt'] ?? ''}')?.toLocal() ?? DateTime.now(),
    source: '${j['source'] ?? ''}',
  );

  final String name;
  final String path;
  final String mime;
  final int size;
  final DateTime savedAt;
  final String source;

  bool get isImage => mime.startsWith('image/');
  bool get isPdf => mime.contains('pdf') || name.toLowerCase().endsWith('.pdf');

  Map<String, dynamic> toJson() => {
    'name': name,
    'path': path,
    'mime': mime,
    'size': size,
    'savedAt': savedAt.toUtc().toIso8601String(),
    'source': source,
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
  }) async {
    final docs = await getApplicationDocumentsDirectory();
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
    );
    final items = await all();
    await _write([item, ...items]);
    return item;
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

/// Opens a downloaded file: images and (on iPhone) PDFs inside the app, other
/// files through the phone's "open with" sheet.
Future<void> openAppDownload(BuildContext context, AppDownload d) async {
  if (d.isImage || (d.isPdf && Platform.isIOS)) {
    pushPage(context, _LocalFileViewer(download: d));
    return;
  }
  await share.SharePlus.instance.share(
    share.ShareParams(files: [share.XFile(d.path, mimeType: d.mime)]),
  );
}

class _LocalFileViewer extends StatefulWidget {
  const _LocalFileViewer({required this.download});

  final AppDownload download;

  @override
  State<_LocalFileViewer> createState() => _LocalFileViewerState();
}

class _LocalFileViewerState extends State<_LocalFileViewer> {
  WebViewController? controller;

  @override
  void initState() {
    super.initState();
    if (!widget.download.isImage) {
      controller = WebViewController()
        ..setBackgroundColor(Colors.white)
        ..loadFile(widget.download.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.download;
    return Scaffold(
      appBar: AppBar(
        title: Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'مشاركة / فتح بتطبيق آخر',
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () => share.SharePlus.instance.share(
              share.ShareParams(files: [share.XFile(d.path, mimeType: d.mime)]),
            ),
          ),
        ],
      ),
      body: d.isImage
          ? InteractiveViewer(
              maxScale: 6,
              child: Center(child: Image.file(File(d.path))),
            )
          : WebViewWidget(controller: controller!),
    );
  }
}

/// The downloads log: every file the student saved from inside the app.
class DownloadsLogPage extends StatefulWidget {
  const DownloadsLogPage({super.key});

  @override
  State<DownloadsLogPage> createState() => _DownloadsLogPageState();
}

class _DownloadsLogPageState extends State<DownloadsLogPage> {
  List<AppDownload>? items;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    final list = await AppDownloads.all();
    if (mounted) setState(() => items = list);
  }

  String sizeText(int bytes) => bytes >= 1024 * 1024
      ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
      : '${(bytes / 1024).ceil()} KB';

  String dateText(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/'
      '${d.day.toString().padLeft(2, '0')} '
      '${d.hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')}';

  Future<void> confirmRemove(AppDownload d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف الملف'),
        content: Text('هل تريد حذف "${d.name}" من هاتفك؟'),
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
    );
    if (ok == true) {
      await AppDownloads.remove(d);
      await reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = items;
    return Scaffold(
      backgroundColor: Eps.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: EpsPageHeader(
                title: 'سجل التنزيلات',
                onBack: () => Navigator.of(context).maybePop(),
              ),
            ),
            Expanded(
              child: list == null
                  ? const Center(child: CircularProgressIndicator())
                  : list.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(28),
                      child: Center(
                        child: Text(
                          'لا توجد ملفات بعد.\nالملفات التي تنزّلها من موقع الجامعة داخل التطبيق تُحفظ هنا على هاتفك.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            color: Eps.muted,
                            height: 1.8,
                          ),
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: reload,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final d = list[i];
                          return Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => openAppDownload(context, d),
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
                                        color: Eps.blueSoft,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        d.isImage
                                            ? Icons.image_rounded
                                            : d.isPdf
                                            ? Icons.picture_as_pdf_rounded
                                            : Icons.insert_drive_file_rounded,
                                        color: Eps.blue,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            d.name,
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
                                            [
                                              if (d.source.isNotEmpty) d.source,
                                              sizeText(d.size),
                                              dateText(d.savedAt),
                                            ].join(' • '),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 9,
                                              color: Eps.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'حذف',
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        color: Eps.red,
                                      ),
                                      onPressed: () => confirmRemove(d),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
