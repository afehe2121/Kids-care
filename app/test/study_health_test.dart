import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kids_mission/health.dart';
import 'package:kids_mission/study_timer.dart';
import 'package:kids_mission/theme.dart';

Widget arabic(Widget home) => MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: home,
    );

void main() {
  test('guided study credits exactly the age-based focus duration', () {
    for (final minutes in [10, 20, 25]) {
      final steps = studySteps(minutes);
      expect(steps.every((step) => step.minutes > 0), isTrue);
      expect(steps[1].minutes + steps[3].minutes + steps[4].minutes, minutes);
    }
  });

  testWidgets('one timer stops without awarding credit', (tester) async {
    var runs = 0;
    await tester.pumpWidget(arabic(Scaffold(
        body: StudyTimer(
            minutes: 10,
            finish: (_) async {
              runs++;
              return '';
            }))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('خطوات المذاكرة'));
    await tester.pump();
    expect(find.text('خطوة 1 من 5'), findsOneWidget);
    expect(find.text('02:00'), findsOneWidget);
    expect(find.text('تركيز فقط'), findsNothing);
    await tester.tap(find.text('إيقاف الجلسة'));
    await tester.pumpAndSettle();
    expect(find.text('تركيز فقط'), findsOneWidget);
    expect(runs, 0);
  });

  testWidgets('guided steps award one focus session only after the final timer',
      (tester) async {
    final credits = <int>[];
    var now = DateTime(2026, 12, 10, 13);
    await tester.pumpWidget(arabic(Scaffold(
        body: StudyTimer(
      minutes: 10,
      now: () => now,
      finish: (minutes) async {
        credits.add(minutes);
        return 'اتسجّلت';
      },
    ))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('خطوات المذاكرة'));
    await tester.pump();
    final steps = studySteps(10);
    for (var i = 0; i < steps.length; i++) {
      now = now.add(Duration(minutes: steps[i].minutes));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      if (i < steps.length - 1) {
        expect(credits, isEmpty);
        await tester.tap(find.text('الخطوة التالية'));
        await tester.pump();
      }
    }
    await tester.pumpAndSettle();
    expect(credits, [10]);
    expect(find.text('اتسجّلت'), findsOneWidget);
  });

  testWidgets('child saves a habit and parent sees a read-only log',
      (tester) async {
    final today = habitDay(DateTime.now());
    final rows = <String, HabitRow>{};
    await tester.pumpWidget(arabic(HealthPage(
      childId: 'fixture',
      childTheme: kt('space'),
      load: (_) async => rows,
      save: (row) async => rows[today] = row,
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('زود كوباية'));
    await tester.pumpAndSettle();
    expect(rows[today]?['water'], 1);
    expect(find.text('1 كوباية'), findsOneWidget);
    await tester.pumpWidget(arabic(HealthPage(
      key: const ValueKey('parent'),
      childId: 'fixture',
      childTheme: kt('space'),
      readOnly: true,
      load: (_) async => rows,
    )));
    await tester.pumpAndSettle();
    expect(find.text('1 كوباية'), findsOneWidget);
    expect(find.text('زود كوباية'), findsNothing);
    expect(
        tester
            .widget<CheckboxListTile>(find.byType(CheckboxListTile).first)
            .onChanged,
        isNull);
  });
}
