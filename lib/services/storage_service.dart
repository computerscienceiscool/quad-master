import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../models/board.dart';
import '../models/task.dart';
import '../models/task_template.dart';

class StorageService {
  static const String _boardBoxName = 'board';
  static const String _tasksBoxName = 'tasks';
  static const String _settingsBoxName = 'settings';
  static const String _templatesBoxName = 'templates';

  static const int CURRENT_SCHEMA_VERSION = 2;

  late Box _boardBox;
  late Box _tasksBox;
  late Box _settingsBox;
  late Box _templatesBox;

  static const TimeOfDay _defaultReminderTime = TimeOfDay(hour: 17, minute: 0);

  static const Map<String, dynamic> _defaultNotificationSettings = {
    'enableMorning': true,
    'enableMidDay': true,
    'enableEvening': true,
    'morningHour': 8,
    'morningMinute': 0,
    'midDayHour': 14,
    'midDayMinute': 0,
    'eveningHour': 17,
    'eveningMinute': 0,
  };

  final List<String> _corruptDataBackups = [];

  /// Stored values that could not be fully read during this session, as
  /// 'box/backupKey'. Each one was copied to its backup key before loading
  /// carried on without the unreadable parts. Empty when everything loaded
  /// cleanly.
  List<String> get corruptDataBackups => List.unmodifiable(_corruptDataBackups);

  /// Point Hive at the app's private storage. Call once before [init].
  ///
  /// Hive.initFlutter() would use the documents directory, which on Windows
  /// and Linux is the user's Documents folder. The application support
  /// directory is private to the app instead. On web Hive uses IndexedDB
  /// and needs no path.
  static Future<void> initHive() async {
    if (kIsWeb) {
      await Hive.initFlutter();
      return;
    }
    final directory = await getApplicationSupportDirectory();
    Hive.init(directory.path);
  }

  /// Initialize Hive boxes
  Future<void> init() async {
    _boardBox = await Hive.openBox(_boardBoxName);
    _tasksBox = await Hive.openBox(_tasksBoxName);
    _settingsBox = await Hive.openBox(_settingsBoxName);
    _templatesBox = await Hive.openBox(_templatesBoxName);
    
    // Run migrations if needed
    await _checkAndMigrate();
  }

  /// Check schema version and migrate if needed
  Future<void> _checkAndMigrate() async {
    final stored = _settingsBox.get('schemaVersion', defaultValue: 1);
    // An unreadable version is treated as v1; the migration is idempotent.
    final version = stored is int ? stored : 1;

    if (version < CURRENT_SCHEMA_VERSION) {
      await _migrateSchema(version, CURRENT_SCHEMA_VERSION);
    }
  }

  /// Migrate schema between versions
  Future<void> _migrateSchema(int from, int to) async {
    // Step-by-step migrations
    if (from == 1 && to >= 2) {
      await _migrateV1toV2();
    }

    // Update schema version
    await _settingsBox.put('schemaVersion', to);
  }

  /// Migrate from v1 to v2 (add task history)
  Future<void> _migrateV1toV2() async {
    // Unreadable data is left as it is; loadTasks backs it up and skips it.
    final decoded = _decodeJson(_tasksBox.get('all'));
    if (decoded is! List) return;

    final tasks = decoded.map((t) {
      if (t is! Map<String, dynamic>) return t;
      // Add history fields if they don't exist
      if (!t.containsKey('completionHistory')) {
        t['completionHistory'] = [];
        // If task was completed, add that date to history
        if (t['completedAt'] != null) {
          t['completionHistory'] = [t['completedAt']];
        }
      }
      if (!t.containsKey('currentStreak')) {
        t['currentStreak'] = 0;
      }
      if (!t.containsKey('lastCompletedDate')) {
        t['lastCompletedDate'] = t['completedAt'];
      }
      return t;
    }).toList();

    await _tasksBox.put('all', jsonEncode(tasks));
  }

  // ============ Reading Stored Data ============
  //
  // Load methods never throw on bad data. Each record is parsed on its own
  // and unreadable ones are skipped; a value that cannot be decoded at all
  // loads as empty or default. Before anything is skipped, the raw stored
  // value is copied to a backup key, so the next save cannot destroy it.
  // Write errors are not caught, here or in the save methods: if the backup
  // cannot be written, the load throws instead of risking that data.

  /// Decode a stored JSON string. Returns null if [raw] is not a string or
  /// not valid JSON.
  static Object? _decodeJson(Object? raw) {
    if (raw is! String) return null;
    try {
      return jsonDecode(raw);
    } on FormatException {
      return null;
    }
  }

  /// Parse one decoded JSON record. Returns null if it is not a JSON object
  /// or [fromJson] rejects it.
  static T? _parseRecord<T>(
    Object? json,
    T Function(Map<String, dynamic> json) fromJson,
  ) {
    if (json is! Map<String, dynamic>) return null;
    try {
      return fromJson(json);
    } catch (_) {
      // Missing fields, wrong types, unknown enum names, bad dates.
      return null;
    }
  }

  /// Load a JSON list stored under [key], skipping records that cannot be
  /// parsed.
  Future<List<T>> _loadRecords<T>(
    Box box,
    String key,
    T Function(Map<String, dynamic> json) fromJson,
  ) async {
    final raw = box.get(key);
    if (raw == null) return [];

    final decoded = _decodeJson(raw);
    var readAll = decoded is List;
    final records = <T>[];
    if (decoded is List) {
      for (final json in decoded) {
        final record = _parseRecord(json, fromJson);
        if (record == null) {
          readAll = false;
        } else {
          records.add(record);
        }
      }
    }

    if (!readAll) await _backUpUnreadable(box, key, raw);
    return records;
  }

  /// Copy [raw], the value stored under [key], to '<key>.backup.<time>' in
  /// the same box. Nothing is written if an identical backup already exists.
  Future<void> _backUpUnreadable(Box box, String key, Object raw) async {
    final prefix = '$key.backup.';
    String? backupKey;
    for (final existing in box.keys) {
      if (existing is String &&
          existing.startsWith(prefix) &&
          box.get(existing) == raw) {
        backupKey = existing;
        break;
      }
    }

    if (backupKey == null) {
      final base = '$prefix${DateTime.now().toUtc().toIso8601String()}';
      backupKey = base;
      for (var n = 2; box.containsKey(backupKey); n++) {
        backupKey = '$base.$n';
      }
      await box.put(backupKey, raw);
    }

    final entry = '${box.name}/$backupKey';
    if (!_corruptDataBackups.contains(entry)) {
      _corruptDataBackups.add(entry);
      debugPrint('StorageService: ${box.name}/$key could not be fully read. '
          'The stored value was kept as $entry.');
    }
  }

  static Board _boardFromJson(Map<String, dynamic> json) {
    final board = Board.fromJson(json);
    // The home screen lays out exactly four quadrants.
    if (board.quadrants.length != 4) {
      throw FormatException(
          'Board has ${board.quadrants.length} quadrants, expected 4');
    }
    return board;
  }

  static bool _isValidNotificationSetting(String key, Object? value) {
    final defaultValue = _defaultNotificationSettings[key];
    // Keys this version does not know are kept as they are.
    if (defaultValue == null) return true;
    if (defaultValue is bool) return value is bool;
    if (value is! int) return false;
    final limit = key.endsWith('Hour') ? 24 : 60;
    return value >= 0 && value < limit;
  }

  // ============ Board Storage ============

  /// Save board to storage
  Future<void> saveBoard(Board board) async {
    await _boardBox.put('current', jsonEncode(board.toJson()));
  }

  /// Load board from storage. An unreadable board loads as null after its
  /// raw value has been backed up.
  Future<Board?> loadBoard() async {
    final raw = _boardBox.get('current');
    if (raw == null) return null;

    final board = _parseRecord(_decodeJson(raw), _boardFromJson);
    if (board == null) await _backUpUnreadable(_boardBox, 'current', raw);
    return board;
  }

  /// Delete board
  Future<void> deleteBoard() async {
    await _boardBox.delete('current');
  }

  // ============ Tasks Storage ============

  /// Save all tasks to storage
  Future<void> saveTasks(List<Task> tasks) async {
    // Cleanup old history before saving
    for (var task in tasks) {
      task.cleanupOldHistory();
    }
    
    final data = tasks.map((t) => t.toJson()).toList();
    await _tasksBox.put('all', jsonEncode(data));
  }

  /// Load all tasks from storage, skipping any that cannot be read
  Future<List<Task>> loadTasks() =>
      _loadRecords(_tasksBox, 'all', Task.fromJson);

  /// Delete all tasks
  Future<void> deleteTasks() async {
    await _tasksBox.delete('all');
  }

  // ============ Templates Storage ============

  /// Save all templates to storage
  Future<void> saveTemplates(List<TaskTemplate> templates) async {
    final data = templates.map((t) => t.toJson()).toList();
    await _templatesBox.put('all', jsonEncode(data));
  }

  /// Load all templates from storage, skipping any that cannot be read
  Future<List<TaskTemplate>> loadTemplates() =>
      _loadRecords(_templatesBox, 'all', TaskTemplate.fromJson);

  /// Delete all templates
  Future<void> deleteTemplates() async {
    await _templatesBox.delete('all');
  }

  // ============ Settings Storage ============

  /// Save reminder time
  Future<void> saveReminderTime(TimeOfDay time) async {
    await _settingsBox.put('reminderTime', jsonEncode({
      'hour': time.hour,
      'minute': time.minute,
    }));
  }

  /// Load reminder time (default 5:00 PM, also used if the stored value
  /// cannot be read)
  Future<TimeOfDay> loadReminderTime() async {
    final raw = _settingsBox.get('reminderTime');
    if (raw == null) return _defaultReminderTime;

    final json = _decodeJson(raw);
    if (json is Map<String, dynamic>) {
      final hour = json['hour'];
      final minute = json['minute'];
      if (hour is int &&
          hour >= 0 &&
          hour < 24 &&
          minute is int &&
          minute >= 0 &&
          minute < 60) {
        return TimeOfDay(hour: hour, minute: minute);
      }
    }

    await _backUpUnreadable(_settingsBox, 'reminderTime', raw);
    return _defaultReminderTime;
  }

  /// Save notification settings
  Future<void> saveNotificationSettings(Map<String, dynamic> settings) async {
    await _settingsBox.put('notificationSettings', jsonEncode(settings));
  }

  /// Load notification settings. Missing or unreadable values fall back to
  /// their defaults.
  Future<Map<String, dynamic>> loadNotificationSettings() async {
    final settings = Map<String, dynamic>.of(_defaultNotificationSettings);
    final raw = _settingsBox.get('notificationSettings');
    if (raw == null) return settings;

    final json = _decodeJson(raw);
    var readAll = json is Map<String, dynamic>;
    if (json is Map<String, dynamic>) {
      json.forEach((key, value) {
        if (_isValidNotificationSetting(key, value)) {
          settings[key] = value;
        } else {
          readAll = false;
        }
      });
    }

    if (!readAll) {
      await _backUpUnreadable(_settingsBox, 'notificationSettings', raw);
    }
    return settings;
  }

  // ============ Clear All Data ============

  /// Clear all stored data, including backups of unreadable data
  Future<void> clearAll() async {
    await _boardBox.clear();
    await _tasksBox.clear();
    await _settingsBox.clear();
    await _templatesBox.clear();
    _corruptDataBackups.clear();
  }

  /// Export all data (for backup)
  Future<Map<String, dynamic>> exportAllData() async {
    return {
      'board': _boardBox.get('current'),
      'tasks': _tasksBox.get('all'),
      'templates': _templatesBox.get('all'),
      'reminderTime': _settingsBox.get('reminderTime'),
      'notificationSettings': _settingsBox.get('notificationSettings'),
      'schemaVersion': _settingsBox.get('schemaVersion', defaultValue: CURRENT_SCHEMA_VERSION),
      'exportDate': DateTime.now().toIso8601String(),
    };
  }

  /// Import data (from backup)
  Future<void> importData(Map<String, dynamic> data) async {
    if (data['board'] != null) {
      await _boardBox.put('current', data['board']);
    }
    if (data['tasks'] != null) {
      await _tasksBox.put('all', data['tasks']);
    }
    if (data['templates'] != null) {
      await _templatesBox.put('all', data['templates']);
    }
    if (data['reminderTime'] != null) {
      await _settingsBox.put('reminderTime', data['reminderTime']);
    }
    if (data['notificationSettings'] != null) {
      await _settingsBox.put('notificationSettings', data['notificationSettings']);
    }
    
    // Check if migration needed after import
    await _checkAndMigrate();
  }
}
