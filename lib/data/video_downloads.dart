import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lesson videos saved for offline viewing inside the app only.
///
/// Files live in the app's private support folder (not the gallery or shared
/// storage). Each entry remembers the subject it belongs to and the date its
/// access ends, so a downloaded video stops playing when the subscription ends.
class VideoDownloads {
  VideoDownloads._();

  static const _indexKey = 'eps_video_downloads';

  static Future<Map<String, Map<String, dynamic>>> _index() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_indexKey);
      if (raw == null || raw.isEmpty) return {};
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map(
        (k, v) => MapEntry(k, Map<String, dynamic>.from(v as Map)),
      );
    } catch (_) {
      return {};
    }
  }

  static Future<void> _saveIndex(
    Map<String, Map<String, dynamic>> index,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_indexKey, jsonEncode(index));
    } catch (_) {}
  }

  static bool _expired(Map<String, dynamic> entry, DateTime now) {
    final until = entry['validUntil'] as String?;
    if (until == null) return false;
    final date = DateTime.tryParse(until);
    return date == null || !date.isAfter(now);
  }

  static void _deleteFile(String path) {
    final file = File(path);
    if (file.existsSync()) file.deleteSync();
  }

  /// Local path of a downloaded lesson that may still be played, or null.
  /// Expired or missing files are removed here.
  static Future<String?> localPathFor(String lessonId) async {
    try {
      final index = await _index();
      final entry = index[lessonId];
      if (entry == null) return null;
      final path = entry['path'] as String;
      if (_expired(entry, DateTime.now()) || !File(path).existsSync()) {
        _deleteFile(path);
        index.remove(lessonId);
        await _saveIndex(index);
        return null;
      }
      return path;
    } catch (_) {
      return null;
    }
  }

  /// Lesson ids currently saved on this device.
  static Future<Set<String>> downloadedIds() async {
    final index = await _index();
    return index.keys.toSet();
  }

  /// Removes downloads whose access ended. [canWatch] checks a subject with
  /// the loaded subscriptions; pass null when subscriptions were not loaded,
  /// so only the saved end date is used.
  static Future<void> enforce(bool Function(String subjectId)? canWatch) async {
    try {
      final index = await _index();
      final now = DateTime.now();
      var changed = false;
      for (final id in index.keys.toList()) {
        final entry = index[id]!;
        final subjectId = entry['subjectId'] as String? ?? '';
        // Group videos keep the group's access end date, not the subject check.
        final revoked =
            canWatch != null && entry['kind'] != 'chat' && !canWatch(subjectId);
        if (_expired(entry, now) || revoked) {
          _deleteFile(entry['path'] as String);
          index.remove(id);
          changed = true;
        }
      }
      if (changed) await _saveIndex(index);
    } catch (_) {}
  }

  /// Downloads [url] into the private folder and reports progress 0..1.
  /// [validUntil] is when the student's access ends (null = no end date).
  static Future<void> download(
    String lessonId,
    String url, {
    required String subjectId,
    required DateTime? validUntil,
    String kind = 'lesson',
    String title = '',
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
    index[lessonId] = {
      'path': file.path,
      'subjectId': subjectId,
      'kind': kind,
      'title': title,
      'savedAt': DateTime.now().toIso8601String(),
      'validUntil': validUntil?.toIso8601String(),
    };
    await _saveIndex(index);
  }

  /// Every playable download (expired or missing files are dropped), newest
  /// first, each with its id, file size and saved fields.
  static Future<List<Map<String, dynamic>>> entries() async {
    final index = await _index();
    final now = DateTime.now();
    final out = <Map<String, dynamic>>[];
    for (final e in index.entries) {
      final path = e.value['path'] as String? ?? '';
      final file = File(path);
      if (_expired(e.value, now) || !file.existsSync()) continue;
      out.add({...e.value, 'id': e.key, 'size': file.lengthSync()});
    }
    out.sort(
      (a, b) => '${b['savedAt'] ?? ''}'.compareTo('${a['savedAt'] ?? ''}'),
    );
    return out;
  }

  static Future<void> remove(String lessonId) async {
    final index = await _index();
    final entry = index.remove(lessonId);
    if (entry != null) _deleteFile(entry['path'] as String);
    await _saveIndex(index);
  }

  static String _safeName(String id) =>
      id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
}
