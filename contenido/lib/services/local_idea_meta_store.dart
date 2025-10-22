import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalIdeaMetaStore {
  static const _kImagePathsKey = 'idea_image_paths_v1';
  static const _kSchedulesKey = 'idea_schedule_epoch_v1';

  Future<Map<String, String>> _getImagePaths() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_kImagePathsKey);
    if (jsonStr == null) return {};
    final Map<String, dynamic> data = json.decode(jsonStr);
    return data.map((k, v) => MapEntry(k, v as String));
  }

  Future<void> _saveImagePaths(Map<String, String> map) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kImagePathsKey, json.encode(map));
  }

  Future<Map<String, int>> _getSchedules() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_kSchedulesKey);
    if (jsonStr == null) return {};
    final Map<String, dynamic> data = json.decode(jsonStr);
    return data.map((k, v) => MapEntry(k, (v as num).toInt()));
  }

  Future<void> _saveSchedules(Map<String, int> map) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSchedulesKey, json.encode(map));
  }

  // Public API
  Future<String?> getImagePath(String ideaId) async {
    final map = await _getImagePaths();
    return map[ideaId];
  }

  Future<void> setImagePath(String ideaId, String path) async {
    final map = await _getImagePaths();
    map[ideaId] = path;
    await _saveImagePaths(map);
  }

  Future<void> removeImagePath(String ideaId) async {
    final map = await _getImagePaths();
    map.remove(ideaId);
    await _saveImagePaths(map);
  }

  Future<Map<String, String>> getAllImagePaths() => _getImagePaths();

  Future<DateTime?> getSchedule(String ideaId) async {
    final map = await _getSchedules();
    final epoch = map[ideaId];
    if (epoch == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(epoch);
  }

  Future<void> setSchedule(String ideaId, DateTime when) async {
    final map = await _getSchedules();
    map[ideaId] = when.millisecondsSinceEpoch;
    await _saveSchedules(map);
  }

  Future<void> removeSchedule(String ideaId) async {
    final map = await _getSchedules();
    map.remove(ideaId);
    await _saveSchedules(map);
  }

  Future<Map<String, DateTime>> getAllSchedules() async {
    final map = await _getSchedules();
    return map.map((k, v) => MapEntry(k, DateTime.fromMillisecondsSinceEpoch(v)));
  }

  // Utility to persist a picked file into app documents directory
  Future<String> persistToAppDir(File source, {String? suggestedName}) async {
    final dir = await getApplicationDocumentsDirectory();
    final subdir = Directory(p.join(dir.path, 'ideas'));
    if (!await subdir.exists()) {
      await subdir.create(recursive: true);
    }
    final fileName = suggestedName ??
        '${DateTime.now().millisecondsSinceEpoch}_${p.basename(source.path)}';
    final destPath = p.join(subdir.path, fileName);
    final destFile = await source.copy(destPath);
    return destFile.path;
  }

  Future<void> deleteFileIfExists(String path) async {
    try {
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {
      // ignore
    }
  }
}
