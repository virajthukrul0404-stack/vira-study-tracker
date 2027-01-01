import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vira_study/library.dart';
import 'package:vira_study/outline.dart';
import 'package:vira_study/shelf.dart';
import 'package:vira_study/style.dart';

void main() {
  test('Reject truncated and malformed lists', () {
    for (final input in [
      '1|1|Chapter|v',
      '1|Chapter\nEND',
      'END',
      '1|1|A|2\nEND\n2||B|4',
    ]) {
      expect(() => parseContents(input), throwsFormatException);
    }
  });
  testWidgets('Paste, review and append a book in one save', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final db = Library(NativeDatabase.memory());
    addTearDown(db.close);
    final b = Outline.create(true, 'Algorithms');
    await db.saveOutline(null, b);
    await t.pumpWidget(
      MaterialApp(theme: appearance(false), home: Reader(db, b)),
    );
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }

    await tap('Paste from Gemini');
    await t.enterText(
      find.byType(TextField),
      '```text\n1|01.|Trees|vii\n2|01.01|Types|2\n3|(a)|Nodes|3\n1||Graph[?]|5\nEND\n```',
    );
    await tap('Review');
    expect((await db.outlines(true)).single.visible, isEmpty);
    await tap('I checked the entries');
    await tap('Save');
    final doc = (await db.outlines(true)).single;
    expect(doc.visible.length, 4);
    expect(doc.leaves.length, 2);
    expect(doc.flagged, 1);
    expect(doc.rows[doc.visible.first]!['page'], 'vii');
    expect(doc.rows[doc.visible.first]!['number'], '01.');
  });
}
