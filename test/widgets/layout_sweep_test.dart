import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/screens/daily_screen.dart';
import 'package:quad_master/screens/home_screen.dart';
import 'package:quad_master/screens/pillar_screen.dart';
import 'package:quad_master/screens/weekly_screen.dart';
import 'package:quad_master/widgets/undo_toast.dart';

import 'test_harness.dart';

const longName = 'Career and Professional Growth Goals 2027';

FakeStorageService busyStorage() => FakeStorageService(
      board: sampleBoard(names: [longName, 'Health', 'Family', 'Growth']),
      tasks: [
        for (var i = 0; i < 8; i++)
          sampleTask('d$i', 'q${i % 4 + 1}',
              name: i == 0 ? 'A rather long task name that needs to wrap' : null),
        for (var i = 0; i < 8; i++)
          sampleTask('w$i', 'q${i % 4 + 1}', frequency: TaskFrequency.weekly),
      ],
    );

void main() {
  setUpAll(mockPlatformChannels);

  for (final size in layoutSizes) {
    for (final scale in [1.0, 2.0]) {
      final surface = describeSurface(size, scale);

      testWidgets('Home, Quick Add and Pillar lay out at $surface', (tester) async {
        setSurface(tester, size, textScale: scale);
        final appState =
            await pumpApp(tester, const HomeScreen(), storage: busyStorage());
        expect(tester.takeException(), isNull);

        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        await tester.tap(find.text(longName));
        await tester.pumpAndSettle();
        expect(find.byType(PillarScreen), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('add new'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await appState.completeTask('d0');
        await tester.pump();
        expect(find.byType(UndoToast), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 5));

        await tester.tap(find.text('Weekly $longName'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('Daily and Weekly lay out at $surface', (tester) async {
        setSurface(tester, size, textScale: scale);
        final appState =
            await pumpApp(tester, const DailyScreen(), storage: busyStorage());
        expect(tester.takeException(), isNull);
        await appState.completeTask('d1');
        await tester.pump();
        expect(find.byType(UndoToast), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 5));

        await pumpApp(tester, const WeeklyScreen(), storage: busyStorage());
        expect(tester.takeException(), isNull);
      });

      testWidgets('empty Pillar lays out at $surface', (tester) async {
        setSurface(tester, size, textScale: scale);
        await pumpApp(tester, const PillarScreen(quadrantId: 'q1'));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
