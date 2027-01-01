import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

ThemeData appearance(bool light) {
  final fg = light ? const Color(0xff131313) : const Color(0xfff6f6f6);
  final bg = light ? const Color(0xfffafafa) : const Color(0xff090909);
  final panel = light ? Colors.white : const Color(0xff121212);
  final line = light ? const Color(0xffdedede) : const Color(0xff2a2a2a);
  final sub = light ? const Color(0xff606060) : const Color(0xffababab);
  final accent = light ? const Color(0xff4554ac) : const Color(0xffadbaff);
  final mint = light ? const Color(0xff11755f) : const Color(0xff73d7b5);
  final tint = light ? const Color(0xffe9ecff) : const Color(0xff20253b);
  final color = (light ? const ColorScheme.light() : const ColorScheme.dark())
      .copyWith(
        primary: accent,
        onPrimary: bg,
        secondary: mint,
        onSecondary: bg,
        secondaryContainer: tint,
        onSecondaryContainer: accent,
        tertiary: light ? const Color(0xff925600) : const Color(0xffffc580),
        onTertiary: bg,
        surface: bg,
        onSurface: fg,
        onSurfaceVariant: sub,
        surfaceContainer: panel,
        surfaceContainerLow: panel,
        surfaceContainerHigh: panel,
        surfaceContainerHighest: line,
        outlineVariant: line,
        outline: sub,
        inverseSurface: fg,
        onInverseSurface: bg,
        inversePrimary: bg,
        surfaceTint: Colors.transparent,
        error: light ? const Color(0xffb2314b) : const Color(0xffff939d),
        onError: bg,
      );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Manrope',
    colorScheme: color,
    scaffoldBackgroundColor: bg,
    dividerColor: line,
    dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
    visualDensity: VisualDensity.standard,
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size.square(48),
        iconSize: 21,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        shape: shape,
        textStyle: const TextStyle(
          fontFamily: 'Manrope',
          fontWeight: FontWeight.w800,
          fontSize: 14,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: panel,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: line),
        borderRadius: BorderRadius.circular(20),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: bg,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      errorMaxLines: 5,
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: line),
        borderRadius: BorderRadius.circular(12),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: fg,
      actionTextColor: bg,
      contentTextStyle: TextStyle(
        color: bg,
        fontFamily: 'Manrope',
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

extension Palette on BuildContext {
  ColorScheme get cs => Theme.of(this).colorScheme;
  Color get ink => cs.onSurface;
  Color get muted => cs.onSurfaceVariant;
  Color get line => cs.outlineVariant;
  BoxDecoration panel([double radius = 18]) => BoxDecoration(
    color: cs.surfaceContainer,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: line),
  );
}

TextStyle type(
  double size, {
  Color? color,
  FontWeight weight = FontWeight.w600,
  double spacing = 0,
}) => TextStyle(
  fontSize: size,
  color: color,
  fontWeight: weight,
  letterSpacing: spacing,
  height: 1.4,
);

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Transform(
        transform: Matrix4.skewX(-0.31),
        alignment: Alignment.center,
        child: Row(
          children: [
            for (int i = 0; i < 3; i++)
              Container(
                width: 5,
                height: 22,
                margin: const EdgeInsets.symmetric(horizontal: 1.4),
                color: i == 2 ? context.cs.primary : context.ink,
              ),
          ],
        ),
      ),
      const SizedBox(width: 14),
      Text('VIRA', style: type(22, weight: FontWeight.w800, spacing: 1.2)),
    ],
  );
}

// Each outline is an individually projected plane in the stack.
class StackArt extends CustomPainter {
  final Color ink, base;
  StackArt(this.ink, this.base);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final scale = math.min(size.width / 320, size.height / 232);
    canvas.scale(scale, scale);
    for (int i = 17; i >= 0; i--) {
      canvas.save();
      canvas.translate(0, -46 + i * 5.55);
      canvas.scale(1.0, .54);
      canvas.rotate(-math.pi / 4);
      final rect = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-90, -90, 180, 180),
        const Radius.circular(22),
      );
      canvas.drawRRect(rect, Paint()..color = i == 0 ? ink : base);
      canvas.drawRRect(
        rect,
        Paint()
          ..color = ink
          ..strokeWidth = 1.65
          ..style = PaintingStyle.stroke,
      );
      if (i == 0) {
        canvas.drawPath(
          Path()
            ..moveTo(-20, -28)
            ..lineTo(32, 0)
            ..lineTo(-20, 28)
            ..close(),
          Paint()..color = base,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(StackArt old) => old.ink != ink || old.base != base;
}

class Preview extends StatelessWidget {
  final String url;
  final double width;
  const Preview(this.url, this.width, {super.key});
  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: context.line,
      child: Icon(Icons.play_arrow_rounded, color: context.muted),
    );
    return SizedBox(
      width: width,
      height: width * 9 / 16,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: url.isEmpty
            ? fallback
            : Image.network(
                url,
                fit: BoxFit.cover,
                cacheWidth: (width * MediaQuery.devicePixelRatioOf(context))
                    .ceil()
                    .clamp(96, 320),
                errorBuilder: (_, _, _) => fallback,
                frameBuilder: (_, child, frame, _) =>
                    frame == null ? fallback : child,
              ),
      ),
    );
  }
}
