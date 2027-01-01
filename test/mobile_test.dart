import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vira_study/library.dart';
import 'package:vira_study/main.dart';
import 'package:vira_study/snapshot.dart';
import 'sync_test.dart' show course;

void main() {
  for (final size in [
    const Size(1080, 2378),
    const Size(2378, 1080),
    const Size(960, 1950),
  ]) {
    testWidgets('VIRA mobile navigation preserves saved data at $size', (
      t,
    ) async {
      t.view.devicePixelRatio = 3;
      t.view.physicalSize = size;
      t.view.padding = FakeViewPadding(top: 78, bottom: 48);
      addTearDown(t.view.reset);
      if (size.width == 960) {
        t.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      }
      final db = Library(NativeDatabase.memory());
      addTearDown(db.close);
      await db.importList(course);
      final now = DateTime.now();
      await db.tick('PL1', 'a', localDay(now));
      await db.tick(
        'PL1',
        'b',
        localDay(now.subtract(const Duration(days: 105))),
      );
      await db.note('PL1', 'a', 'Keep this note');
      final before = await db.snapshot();
      await t.pumpWidget(ViraApp(db));
      await t.pumpAndSettle();
      expect(
        t.widget<Text>(find.text('VIRA')).style!.fontWeight,
        FontWeight.w800,
      );
      Future<void> pick(String label) async {
        final f = find.text(label).last;
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: label);
      }

      for (final label in ['Today', 'Study', 'DSA', 'College', 'Progress']) {
        expect(find.text(label).last.hitTestable(), findsOneWidget);
      }
      await pick('GATE CS plan');
      expect(find.text('Study plan'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await pick('DSA');
      expect(find.text('Add problem'), findsOneWidget);
      await pick('College');
      await pick('Assignments');
      await pick('Progress');
      await t.scrollUntilVisible(
        find.byTooltip('Earlier weeks'),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      await t.pumpAndSettle();
      if (size.width <= 1080) {
        expect(find.textContaining('1 completed '), findsOneWidget);
        await t.tap(find.byTooltip('Earlier weeks'));
        await t.pumpAndSettle();
        expect(find.textContaining('1 completed '), findsOneWidget);
        expect(
          t
              .widget<IconButton>(
                find.widgetWithIcon(IconButton, Icons.chevron_right).last,
              )
              .onPressed,
          isNotNull,
        );
        await t.tap(find.byTooltip('Later weeks'));
        await t.pumpAndSettle();
      } else {
        expect(find.textContaining('2 completed '), findsOneWidget);
      }
      await pick('Study');
      await t.scrollUntilVisible(
        find.text('Algorithms'),
        80,
        scrollable: find.byType(Scrollable).last,
      );
      await pick('Algorithms');
      expect(find.text('2 of 2 lectures'), findsOneWidget);
      expect(await db.snapshot(), before);
      expect(t.takeException(), isNull);
    });
  }
}
