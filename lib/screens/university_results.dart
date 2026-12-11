part of '../main.dart';

/// One results website per faculty, from the admin setting: one line each,
/// `name | url` (a bare url is accepted too).
List<({String name, String url})> parseResultsLinks(String raw) {
  final links = <({String name, String url})>[];
  for (final line in raw.split(RegExp(r'[\r\n]+'))) {
    final text = line.trim();
    if (text.isEmpty) {
      continue;
    }
    final bar = text.lastIndexOf('|');
    final url = (bar < 0 ? text : text.substring(bar + 1)).trim();
    var name = bar < 0 ? '' : text.substring(0, bar).trim();
    if (!url.startsWith('http')) {
      continue;
    }
    if (name.isEmpty) {
      name = url.contains('/FST/') ? 'كلية العلوم والتقنيات' : 'نتائج الجامعة';
    }
    links.add((name: name, url: url));
  }
  return links.isEmpty
      ? [
          (
            name: 'كلية العلوم والتقنيات',
            url: LearnStore.defaultUniversityResultsUrl,
          ),
        ]
      : links;
}

/// Opens the university results website inside the app. The student signs in
/// on the university's own page; nothing they type passes through Epsilon.
/// The results entry point: one card per faculty from the admin setting.
/// Tapping a faculty opens its results website in the viewer below.
class UniversityResultsPage extends StatelessWidget {
  const UniversityResultsPage({required this.url, super.key});

  /// The admin setting: one or more faculty links (see [parseResultsLinks]).
  final String url;

  @override
  Widget build(BuildContext context) {
    final links = parseResultsLinks(url);
    final colors = [Eps.blue, Eps.green, Eps.orangeInk, Eps.navy2];
    return Scaffold(
      backgroundColor: Eps.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: EpsPageHeader(
                title: 'نتائجي الجامعية',
                onBack: () => Navigator.of(context).maybePop(),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: const LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: [Eps.blue, Eps.navy],
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'اختر كليتك',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'افتح موقع نتائج كليتك مباشرة من التطبيق',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.85),
                                  fontSize: 10,
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${links.length} كلية',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.95,
                    children: [
                      for (var i = 0; i < links.length; i++)
                        _FacultyResultCard(
                          name: links[i].name,
                          color: colors[i % colors.length],
                          onTap: () => pushPage(
                            context,
                            UniversityResultsViewer(
                              url: url,
                              initial: links[i].url,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'تسجيل الدخول يتم على موقع الجامعة نفسه، ولا تمر بياناتك عبر إبسيلون.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 9,
                      color: Eps.muted,
                      height: 1.6,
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

class _FacultyResultCard extends StatelessWidget {
  const _FacultyResultCard({
    required this.name,
    required this.color,
    required this.onTap,
  });

  final String name;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Eps.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.school_rounded, color: color, size: 24),
              ),
              const Spacer(),
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: Eps.ink,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    'عرض النتائج',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.arrow_back_rounded, size: 14, color: color),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows one faculty's results website, with the other faculties as chips.
class UniversityResultsViewer extends StatefulWidget {
  const UniversityResultsViewer({required this.url, this.initial, super.key});

  /// The admin setting: one or more faculty links (see [parseResultsLinks]).
  final String url;

  /// The faculty chosen on the list page.
  final String? initial;

  @override
  State<UniversityResultsViewer> createState() =>
      _UniversityResultsViewerState();
}

class _UniversityResultsViewerState extends State<UniversityResultsViewer> {
  late final links = parseResultsLinks(widget.url);
  late String url = widget.initial ?? links.first.url;
  WebViewController? controller;
  int progress = 0;
  bool failed = false;

  /// The university site is built for computers; on a phone it is shown
  /// smaller so the whole page fits, with + / − to adjust.
  double? zoom;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      return;
    }
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (value) {
            if (mounted) {
              setState(() => progress = value);
            }
          },
          onPageStarted: (_) {
            if (mounted) {
              setState(() => failed = false);
            }
          },
          onPageFinished: (_) {
            applyZoom();
            controller
                ?.runJavaScript(_downloadCatcherJs)
                .catchError((Object _) {});
          },
          // A link to a file (or a download the page starts) is fetched
          // inside the page and saved in the app's downloads log.
          onNavigationRequest: (request) {
            if (_looksLikeFile(request.url)) {
              controller
                  ?.runJavaScript(
                    'window.__epsFetch && window.__epsFetch(${jsonEncode(request.url)});',
                  )
                  .catchError((Object _) {});
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame ?? true) {
              if (mounted) {
                setState(() => failed = true);
              }
            }
          },
        ),
      )
      ..addJavaScriptChannel('EpsDownload', onMessageReceived: onDownload)
      ..loadRequest(Uri.parse(url));
    final platform = controller!.platform;
    if (platform is AndroidWebViewController) {
      unawaited(platform.enableZoom(true));
    }
  }

  /// The page is drawn at a fixed 1000px width, then scaled to the phone.
  double mobileZoom = 0.4;

  void applyZoom() {
    final z = (mobileZoom * 100).round() / 100;
    controller
        ?.runJavaScript(
          "document.body.style.width='1000px';"
          "document.body.style.zoom='$z';",
        )
        .catchError((Object _) {});
  }

  void setMobileZoom(double value) {
    setState(() => mobileZoom = value.clamp(0.25, 1.2));
    applyZoom();
  }

  void choose(String next) {
    if (next == url) {
      return;
    }
    setState(() {
      url = next;
      failed = false;
      progress = 0;
    });
    controller?.loadRequest(Uri.parse(next));
  }

  static bool _looksLikeFile(String url) => RegExp(
    r'\.(pdf|docx?|xlsx?|zip)([?#]|$)',
    caseSensitive: false,
  ).hasMatch(url);

  String get facultyName =>
      links.firstWhere((l) => l.url == url, orElse: () => links.first).name;

  /// A file sent by the page script: saved on the phone and logged.
  Future<void> onDownload(JavaScriptMessage message) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final data = jsonDecode(message.message);
      if (data is! Map) return;
      if (data['status'] == 'start') {
        messenger.showSnackBar(
          const SnackBar(content: Text('جارِ حفظ الملف في سجل التنزيلات...')),
        );
        return;
      }
      if (data['status'] == 'error') {
        messenger.showSnackBar(
          const SnackBar(content: Text('تعذر تنزيل الملف. أعد المحاولة.')),
        );
        return;
      }
      final bytes = base64Decode('${data['data'] ?? ''}');
      if (bytes.isEmpty) return;
      final item = await AppDownloads.save(
        bytes: bytes,
        name: '${data['name'] ?? 'document'}',
        mime: '${data['mime'] ?? 'application/octet-stream'}',
        source: facultyName,
      );
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('تم حفظ "${item.name}" في سجل التنزيلات'),
            action: SnackBarAction(
              label: 'فتح',
              onPressed: () => openAppDownload(context, item),
            ),
          ),
        );
    } on Object {
      messenger.showSnackBar(
        const SnackBar(content: Text('تعذر حفظ الملف على الهاتف.')),
      );
    }
  }

  Future<bool> goBackInSite() async {
    final c = controller;
    if (c != null && await c.canGoBack()) {
      await c.goBack();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) {
          return;
        }
        if (!await goBackInSite() && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: Eps.bg,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: EpsPageHeader(
                  title: links
                      .firstWhere(
                        (l) => l.url == url,
                        orElse: () => links.first,
                      )
                      .name,
                  onBack: () => Navigator.of(context).maybePop(),
                  action: kIsWeb
                      ? null
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            EpsIconButton(
                              icon: Icons.download_rounded,
                              tooltip: 'سجل التنزيلات',
                              onTap: () =>
                                  pushPage(context, const DownloadsLogPage()),
                            ),
                            const SizedBox(width: 6),
                            EpsIconButton(
                              icon: Icons.refresh_rounded,
                              tooltip: 'تحديث',
                              onTap: () => controller?.reload(),
                            ),
                          ],
                        ),
                ),
              ),
              if (links.length > 1)
                SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    children: [
                      for (final link in links)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: ChoiceChip(
                            label: Text(
                              link.name,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: link.url == url ? Colors.white : Eps.ink,
                              ),
                            ),
                            selected: link.url == url,
                            showCheckmark: false,
                            selectedColor: Eps.blue,
                            backgroundColor: Colors.white,
                            side: BorderSide(
                              color: link.url == url ? Eps.blue : Eps.line,
                            ),
                            onSelected: (_) => choose(link.url),
                          ),
                        ),
                    ],
                  ),
                ),
              if (!kIsWeb && progress < 100)
                LinearProgressIndicator(
                  value: progress / 100,
                  minHeight: 2,
                  color: Eps.blue,
                  backgroundColor: Eps.line,
                ),
              Expanded(
                child: failed
                    ? _ResultsError(onRetry: () => controller?.reload())
                    : kIsWeb
                    ? LayoutBuilder(
                        builder: (context, box) {
                          final z =
                              zoom ??
                              (box.maxWidth < 700
                                  ? (box.maxWidth / 1000).clamp(0.35, 1.0)
                                  : 1.0);
                          final shown = (z * 100).round() / 100;
                          return Column(
                            children: [
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                color: Eps.blueSoft,
                                child: Row(
                                  children: [
                                    const Spacer(),
                                    IconButton(
                                      tooltip: 'تصغير',
                                      icon: const Icon(
                                        Icons.zoom_out_rounded,
                                        color: Eps.blue,
                                      ),
                                      onPressed: () => setState(
                                        () => zoom = (shown - 0.1).clamp(
                                          0.3,
                                          1.5,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'تكبير',
                                      icon: const Icon(
                                        Icons.zoom_in_rounded,
                                        color: Eps.blue,
                                      ),
                                      onPressed: () => setState(
                                        () => zoom = (shown + 0.1).clamp(
                                          0.3,
                                          1.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: ClipRect(
                                  child: webIframe(url, zoom: shown),
                                ),
                              ),
                            ],
                          );
                        },
                      )
                    : Column(
                        children: [
                          Row(
                            children: [
                              const Spacer(),
                              IconButton(
                                tooltip: 'تصغير',
                                icon: const Icon(
                                  Icons.zoom_out_rounded,
                                  color: Eps.blue,
                                ),
                                onPressed: () =>
                                    setMobileZoom(mobileZoom - 0.05),
                              ),
                              IconButton(
                                tooltip: 'تكبير',
                                icon: const Icon(
                                  Icons.zoom_in_rounded,
                                  color: Eps.blue,
                                ),
                                onPressed: () =>
                                    setMobileZoom(mobileZoom + 0.05),
                              ),
                            ],
                          ),
                          Expanded(
                            child: WebViewWidget(controller: controller!),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultsError extends StatelessWidget {
  const _ResultsError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const EpsMark(
            icon: Icons.wifi_off_rounded,
            tone: EpsTone.red,
            size: 60,
          ),
          const SizedBox(height: 12),
          const Text(
            'تعذر فتح موقع الجامعة',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const Text(
            'تحقق من اتصالك بالإنترنت ثم أعد المحاولة.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10, color: Eps.muted),
          ),
          const SizedBox(height: 16),
          EpsPrimaryButton(label: 'إعادة المحاولة', onPressed: onRetry),
        ],
      ),
    );
  }
}

/// Home card that opens the university results page.
class UniversityResultsCard extends StatelessWidget {
  const UniversityResultsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final url = LearnScope.of(context).universityResultsUrl;
    return Padding(
      padding: const EdgeInsets.only(top: 9),
      child: FlatCard(
        onTap: () => pushPage(context, UniversityResultsPage(url: url)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Eps.greenSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.fact_check_outlined,
                color: Eps.green,
                size: 21,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'نتائجي الجامعية',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Eps.ink,
                      height: 1.5,
                    ),
                  ),
                  Text(
                    'ادخل بمعلوماتك في موقع الجامعة لرؤية نتائجك',
                    style: TextStyle(
                      fontSize: 7,
                      color: Eps.muted,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Eps.ink, size: 18),
          ],
        ),
      ),
    );
  }
}

/// Home card that opens the archive: files shared by students, by faculty
/// and track.
class ArchiveCard extends StatelessWidget {
  const ArchiveCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 9),
      child: FlatCard(
        onTap: () => pushPage(context, const StudentFilesScreen()),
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
                Icons.folder_shared_outlined,
                color: Eps.blue,
                size: 21,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('الأرشيف', 'Archives'),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Eps.ink,
                      height: 1.5,
                    ),
                  ),
                  Text(
                    tr(
                      'ملفات مشتركة من الطلاب، حسب الكلية والتخصص',
                      'Fichiers partagés par les étudiants, par faculté et filière',
                    ),
                    style: const TextStyle(fontSize: 9, color: Eps.muted),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_left_rounded, color: Eps.muted),
          ],
        ),
      ),
    );
  }
}

/// Injected in the university site: a download (a file link, or a form
/// button such as "Télécharger la fiche") is fetched inside the page with the
/// student's session and handed to the app, which keeps it on the phone.
const _downloadCatcherJs = r'''
(function () {
  if (window.__epsDl) return;
  window.__epsDl = true;
  var labelRe = /t[ée]l[ée]charg|download|fiche|d[ée]rogation|imprimer|print|pdf|تحميل|تنزيل|استمارة|طلب/i;
  var fileRe = /\.(pdf|docx?|xlsx?|zip)([?#]|$)/i;
  var lastLabel = '';
  var bypass = false;
  function labelOf(el) {
    if (!el) return '';
    return ((el.innerText || el.value || el.title ||
      (el.getAttribute && el.getAttribute('aria-label')) || '') + '').trim();
  }
  function post(obj) {
    try { EpsDownload.postMessage(JSON.stringify(obj)); } catch (e) {}
  }
  function b64(buf) {
    var bytes = new Uint8Array(buf), s = '', step = 0x8000;
    for (var i = 0; i < bytes.length; i += step) {
      s += String.fromCharCode.apply(null, bytes.subarray(i, i + step));
    }
    return btoa(s);
  }
  function nameOf(res, fallback) {
    var cd = res.headers.get('content-disposition') || '';
    var m = /filename\*?=(?:UTF-8'')?"?([^";]+)"?/i.exec(cd);
    if (m) { try { return decodeURIComponent(m[1]); } catch (e) { return m[1]; } }
    var path = (res.url || '').split('?')[0].split('/').pop();
    if (path && path.indexOf('.') > 0) return path;
    return (fallback || 'document').slice(0, 60);
  }
  function isFile(res) {
    var ct = (res.headers.get('content-type') || '').toLowerCase();
    var cd = (res.headers.get('content-disposition') || '').toLowerCase();
    if (cd.indexOf('attachment') >= 0) return true;
    return !!ct && !/text\/|json|xml|javascript|css/.test(ct);
  }
  function save(res, label) {
    post({ status: 'start' });
    return res.arrayBuffer().then(function (buf) {
      post({
        name: nameOf(res, label),
        mime: (res.headers.get('content-type') || 'application/octet-stream').split(';')[0],
        data: b64(buf)
      });
    });
  }
  window.__epsFetch = function (u) {
    fetch(u, { credentials: 'include' }).then(function (r) {
      if (isFile(r)) return save(r, lastLabel);
      bypass = true; location.href = u;
    }).catch(function () { post({ status: 'error' }); });
  };
  document.addEventListener('click', function (e) {
    var el = e.target && e.target.closest ?
      e.target.closest('a,button,input[type=submit],input[type=button],input[type=image]') : null;
    lastLabel = labelOf(el);
    if (el && el.tagName === 'A' && /^https?:/.test(el.href || '') &&
        (fileRe.test(el.href) || el.hasAttribute('download'))) {
      e.preventDefault(); e.stopPropagation();
      window.__epsFetch(el.href);
    }
  }, true);
  var nativeSubmit = HTMLFormElement.prototype.submit;
  function submitNative(form, submitter) {
    if (submitter && submitter.name) {
      var h = document.createElement('input');
      h.type = 'hidden'; h.name = submitter.name; h.value = submitter.value || '';
      form.appendChild(h);
    }
    bypass = true;
    nativeSubmit.call(form);
  }
  function viaFetch(form, submitter) {
    var fd = new FormData(form);
    if (submitter && submitter.name) fd.append(submitter.name, submitter.value || '');
    var method = (form.getAttribute('method') || 'GET').toUpperCase();
    var action = form.action || location.href;
    var req = method === 'POST'
      ? fetch(action, {
          method: 'POST', credentials: 'include',
          body: form.enctype === 'multipart/form-data' ? fd : new URLSearchParams(fd)
        })
      : fetch(action + (action.indexOf('?') < 0 ? '?' : '&') + new URLSearchParams(fd),
          { credentials: 'include' });
    req.then(function (r) {
      if (isFile(r)) return save(r, labelOf(submitter) || lastLabel);
      submitNative(form, submitter);
    }).catch(function () { submitNative(form, submitter); });
  }
  document.addEventListener('submit', function (e) {
    if (bypass) { bypass = false; return; }
    var label = labelOf(e.submitter) || lastLabel;
    if (!labelRe.test(label)) return;
    e.preventDefault();
    viaFetch(e.target, e.submitter);
  }, true);
  HTMLFormElement.prototype.submit = function () {
    if (bypass || !labelRe.test(lastLabel)) {
      bypass = false;
      return nativeSubmit.call(this);
    }
    viaFetch(this, null);
  };
})();
''';
