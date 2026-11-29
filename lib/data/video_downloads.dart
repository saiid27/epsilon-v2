import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores lesson videos in the app's private folder so they play offline.
/// Files are not written to the gallery or shared storage.
class VideoDownloads {
  VideoDownloads._();

  static const _indexKey = 'eps_video_downloads';

  static Future<Map<String, String>> _index() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_indexKey);
      if (raw == null || raw.isEmpty) return {};
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }

  static Future<void> _saveIndex(Map<String, String> index) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_indexKey, jsonEncode(index));
    } catch (_) {}
  }

  /// Local path of a downloaded lesson, or null when it is not downloaded
  /// (or the file was removed by the system).
  static Future<String?> localPathFor(String lessonId) async {
    final index = await _index();
    final path = index[lessonId];
    if (path == null) return null;
    return File(path).existsSync() ? path : null;
  }

  static Future<Set<String>> downloadedIds() async {
    final index = await _index();
    return index.entries
        .where((e) => File(e.value).existsSync())
        .map((e) => e.key)
        .toSet();
  }

  /// Downloads [url] into the private folder and reports progress 0..1.
  static Future<String> download(
    String lessonId,
    String url, {
    void Function(double progress)? onProgress,
  }) async {
    final dir = await getApplicationSupportDirectory();
    final folder = Directory('${dir.path}/offline_videos');
    if (!folder.existsSync()) {
      folder.createSync(recursive: true);
    }
    final file = File('${folder.path}/${_safeName(lessonId)}.mp4');
    final client = http.Client();
    try {
      final response = await client.send(http.Request('GET', Uri.parse(url)));
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}', uri: Uri.parse(url));
      }
      final total = response.contentLength ?? 0;
      var received = 0;
      final sink = file.openWrite();
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress?.call(received / total);
      }
      await sink.close();
    } catch (e) {
      if (file.existsSync()) file.deleteSync();
      rethrow;
    } finally {
      client.close();
    }

    final index = await _index();
    index[lessonId] = file.path;
    await _saveIndex(index);
    return file.path;
  }

  static Future<void> remove(String lessonId) async {
    final index = await _index();
    final path = index.remove(lessonId);
    if (path != null) {
      final file = File(path);
      if (file.existsSync()) file.deleteSync();
    }
    await _saveIndex(index);
  }

  static String _safeName(String id) =>
      id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
}
