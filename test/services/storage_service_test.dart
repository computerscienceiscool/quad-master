import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/services/storage_service.dart';

// These tests run the real StorageService on real Hive files in a temporary
// directory. They use plain test() rather than testWidgets(), because the
// fake async zone of testWidgets stalls real file I/O.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('quad_master_storage_test_');
    Hive.init('${root.path}${Platform.pathSeparator}hive');
  });

  tearDown(() async {
    // Hive keeps global state, so close every box before the next test.
    await Hive.close();
    await root.delete(recursive: true);
  });

  group('initHive', () {
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    late Directory supportDir;
    late Directory documentsDir;

    setUp(() async {
      supportDir = await Directory('${root.path}${Platform.pathSeparator}support')
          .create();
      documentsDir =
          await Directory('${root.path}${Platform.pathSeparator}documents')
              .create();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'getApplicationSupportDirectory':
            return supportDir.path;
          case 'getApplicationDocumentsDirectory':
            return documentsDir.path;
        }
        return null;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('stores the boxes in the application support directory', () async {
      await StorageService.initHive();
      final storage = StorageService();
      await storage.init();
      await storage.saveTasks([
        Task(id: 't1', quadrantId: 'q1', name: 'Read', frequency: TaskFrequency.daily),
      ]);

      final supportFiles = supportDir
          .listSync()
          .map((e) => e.uri.pathSegments.last)
          .toSet();
      expect(
        supportFiles,
        containsAll(
            ['board.hive', 'tasks.hive', 'settings.hive', 'templates.hive']),
      );
      expect(documentsDir.listSync(), isEmpty);
    });
  });
}
