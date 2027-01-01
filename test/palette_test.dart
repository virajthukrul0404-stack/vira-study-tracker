import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vira_study/style.dart';

void main() {
  for (final light in [true, false]) {
    test('Accent contrast on light=$light', () {
      final c = appearance(light).colorScheme;
      void readable(Color ink, Color bg) {
        final a = ink.computeLuminance() + .05, b = bg.computeLuminance() + .05;
        expect(
          a > b ? a / b : b / a,
          greaterThanOrEqualTo(4.5),
          reason: '$ink on $bg',
        );
      }

      for (final bg in [c.surface, c.surfaceContainer]) {
        for (final ink in [c.primary, c.secondary, c.tertiary, c.error]) {
          readable(ink, bg);
        }
      }
      readable(c.primary, c.secondaryContainer);
      readable(c.onPrimary, c.primary);
    });
  }
}
