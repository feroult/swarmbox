import 'package:material_ui/material_ui.dart';
import 'package:path_parsing/path_parsing.dart';

import 'icons.g.dart';

/// One shape of an icon, in view-box units: stroked, or [fill]ed with the icon's colour.
final class SbShape {
  const SbShape.path(String this.d, {this.fill = false}) : x = 0, y = 0, w = 0, h = 0, r = 0, _kind = 0;
  const SbShape.rect(this.x, this.y, this.w, this.h, this.r, {this.fill = false}) : d = null, _kind = 1;
  const SbShape.circle(this.x, this.y, this.r, {this.fill = false}) : d = null, w = 0, h = 0, _kind = 2;

  final String? d;
  final double x;
  final double y;
  final double w;
  final double h;

  /// The rect's corner radius, or the circle's radius.
  final double r;
  final bool fill;
  final int _kind;
}

/// An icon: its view box (16, or 14 for Stop), the size the design shows it at, its stroke width, its shapes.
final class SbIconData {
  const SbIconData(this.viewBox, this.size, this.stroke, this.shapes);

  final double viewBox;
  final double size;
  final double stroke;
  final List<SbShape> shapes;
}

/// One of the design's icons (`back`, `mic`, `stop`, `bell`, …), at its own size unless [size] says otherwise, in
/// [color] (the surrounding icon colour by default).
class SbIcon extends StatelessWidget {
  const SbIcon(this.name, {super.key, this.size, this.color, this.semanticLabel});

  final String name;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  static bool has(String name) => sbIcons.containsKey(name);

  @override
  Widget build(BuildContext context) {
    final data = sbIcons[name] ?? (throw ArgumentError.value(name, 'name', 'not an icon of the design'));
    final side = size ?? data.size;
    final icon = SizedBox.square(
      dimension: side,
      child: CustomPaint(painter: _IconPainter(data, color ?? IconTheme.of(context).color ?? const Color(0xFF000000))),
    );
    return semanticLabel == null ? ExcludeSemantics(child: icon) : Semantics(label: semanticLabel, child: icon);
  }
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.data, this.color);

  final SbIconData data;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / data.viewBox);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = data.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = color;
    for (final s in data.shapes) {
      final path = switch (s._kind) {
        0 => _parse(s.d!),
        1 => Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(s.x, s.y, s.w, s.h), Radius.circular(s.r))),
        _ => Path()..addOval(Rect.fromCircle(center: Offset(s.x, s.y), radius: s.r)),
      };
      canvas.drawPath(path, s.fill || data.stroke == 0 ? fill : stroke);
    }
  }

  static Path _parse(String d) {
    final proxy = _PathProxy();
    writeSvgPathDataToPath(d, proxy);
    return proxy.path;
  }

  @override
  bool shouldRepaint(_IconPainter old) => old.data != data || old.color != color;
}

class _PathProxy extends PathProxy {
  final path = Path();

  @override
  void moveTo(double x, double y) => path.moveTo(x, y);

  @override
  void lineTo(double x, double y) => path.lineTo(x, y);

  @override
  void cubicTo(double x1, double y1, double x2, double y2, double x3, double y3) =>
      path.cubicTo(x1, y1, x2, y2, x3, y3);

  @override
  void close() => path.close();
}
