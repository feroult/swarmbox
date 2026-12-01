import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/sb_colors.dart';
import '../theme/sb_theme.dart';
import 'brand.dart';

/// One polygon of the logo on its 32-unit grid (`site/favicon.svg`): its points, its colour and whether it is an
/// agent (1–4, the four squares on the top face) or the cube itself (0). Later polygons paint over earlier ones.
final class _Face {
  const _Face(this.points, this.color, this.agent);

  final List<double> points;
  final Color color;
  final int agent;
}

const _faces = <_Face>[
  _Face([16, 2, 29, 9.5, 16, 17, 3, 9.5], SbBrand.lilac, 0),
  _Face([3, 9.5, 16, 17, 16, 30, 3, 22.5], SbBrand.violet, 0),
  _Face([29, 9.5, 16, 17, 16, 30, 29, 22.5], SbBrand.indigo, 0),
  _Face([16, 4.5, 24.8, 9.5, 16, 14.5, 7.2, 9.5], SbBrand.ink, 0),
  _Face([16, 5.6, 19.2, 7.4, 16, 9.2, 12.8, 7.4], SbBrand.agentCyan, 1),
  _Face([12.2, 7.8, 15.4, 9.6, 12.2, 11.4, 9.0, 9.6], SbBrand.agentPeach, 2),
  _Face([19.8, 7.8, 23.0, 9.6, 19.8, 11.4, 16.6, 9.6], SbBrand.agentMint, 3),
  _Face([16, 10.0, 19.2, 11.8, 16, 13.6, 12.8, 11.8], SbBrand.agentAmber, 4),
];

/// The swarm's grid: a pixel every half unit, as the site's hero.
const _step = 0.5;

bool _inside(double x, double y, List<double> p) {
  var inside = false;
  for (var i = 0, j = p.length - 2; i < p.length; j = i, i += 2) {
    final xi = p[i], yi = p[i + 1], xj = p[j], yj = p[j + 1];
    if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) inside = !inside;
  }
  return inside;
}

/// A pixel of the assembled cube: where it sits on the 32 grid, the face it takes its colour from, its agent.
final class _Target {
  const _Target(this.x, this.y, this.face, this.agent);

  final double x;
  final double y;
  final int face;
  final int agent;
}

final List<_Target> _targets = () {
  final out = <_Target>[];
  for (var gy = 1.25; gy < 31; gy += _step) {
    for (var gx = 2.25; gx < 30; gx += _step) {
      int? face;
      for (var k = 0; k < _faces.length; k++) {
        if (_inside(gx, gy, _faces[k].points)) face = k;
      }
      if (face != null) out.add(_Target(gx, gy, face, _faces[face].agent));
    }
  }
  return out;
}();

/// The swarm's state: every pixel's place and speed, in logical pixels of a square of [size].
final class _Swarm {
  _Swarm(this.size, math.Random random)
    : unit = size * 0.86 / 28, // the cube spans ~28 units
      x = Float64List(_targets.length),
      y = Float64List(_targets.length),
      vx = Float64List(_targets.length),
      vy = Float64List(_targets.length),
      delay = Float64List(_targets.length),
      phase = Float64List(_targets.length) {
    origin = Offset((size - 32 * unit) / 2, (size - 32 * unit) / 2 + unit * 0.5);
    for (var i = 0; i < _targets.length; i++) {
      delay[i] = random.nextDouble();
      phase[i] = random.nextDouble() * math.pi * 2;
      // Start scattered: a loose swarm around the middle.
      final angle = random.nextDouble() * math.pi * 2;
      final radius = (0.55 + random.nextDouble() * 0.7) * size * 0.6;
      x[i] = size / 2 + math.cos(angle) * radius;
      y[i] = size / 2 + math.sin(angle) * radius;
    }
  }

  final double size;
  final double unit;
  late final Offset origin;
  final Float64List x, y, vx, vy, delay, phase;

  /// Seconds since the swarm took off.
  double t = 0;

  /// How much the cube floats and its agents bob (0–1): it fades out when nothing has touched it for a while, and the
  /// swarm then rests.
  double life = 1;

  /// Until when it stays alive without a touch.
  double awakeUntil = _awake;

  /// The fastest pixel's speed at the last step.
  double fastest = double.infinity;

  /// Still: no float, no pixel moving. The ticker can stop.
  bool get resting => life == 0 && fastest < unit * 0.002;

  /// Alive again for a while (a touch).
  void wake() => awakeUntil = math.max(awakeUntil, t + _awake);

  /// When pixel [i] stops wandering and flies to its place: the agents last.
  double start(int i) => delay[i] * 1.1 + (_targets[i].agent > 0 ? 1.2 : 0);

  bool arrived(int i) => t > start(i);

  /// Every pixel in its place, still (reduced motion, a static mark).
  void assemble() {
    t = 10;
    for (var i = 0; i < _targets.length; i++) {
      x[i] = origin.dx + _targets[i].x * unit;
      y[i] = origin.dy + _targets[i].y * unit;
      vx[i] = vy[i] = 0;
      delay[i] = -10;
    }
  }

  /// One step of 1/60 s (the site's frame); [pointer] pushes the pixels near it away.
  void step(Offset? pointer) {
    t += 1 / 60;
    if (pointer != null) wake();
    life = t < awakeUntil ? math.min(1, life + 1 / 60) : math.max(0, life - 1 / 60);
    final bob = math.sin(t * 1.1) * unit * 0.28 * life;
    fastest = 0;
    final reach = unit * 5;
    final push = unit * 0.21;
    final wander = unit * 0.01;
    for (var i = 0; i < _targets.length; i++) {
      final target = _targets[i];
      final tx = origin.dx + target.x * unit;
      var ty = origin.dy + target.y * unit + bob;
      if (target.agent > 0) {
        ty += math.sin(t * 2.2 + target.agent * 1.3) * unit * 0.35 * (t - 3).clamp(0.0, 1.0) * life;
      }
      if (t > start(i)) {
        vx[i] = (vx[i] + (tx - x[i]) * 0.045) * 0.82;
        vy[i] = (vy[i] + (ty - y[i]) * 0.045) * 0.82;
      } else {
        vx[i] = (vx[i] + math.cos(phase[i] + t * 2) * wander) * 0.96;
        vy[i] = (vy[i] + math.sin(phase[i] + t * 2) * wander) * 0.96;
      }
      if (pointer != null) {
        final mx = x[i] - pointer.dx, my = y[i] - pointer.dy;
        final d2 = mx * mx + my * my;
        if (d2 < reach * reach && d2 > 0.0001) {
          final d = math.sqrt(d2);
          final f = (1 - d / reach) * push;
          vx[i] += mx / d * f;
          vy[i] += my / d * f;
        }
      }
      x[i] += vx[i];
      y[i] += vy[i];
      fastest = math.max(fastest, vx[i].abs() + vy[i].abs());
    }
  }
}

/// How long the swarm stays alive after it assembled, or after a touch, before it rests (seconds).
const _awake = 12.0;

/// The SwarmBox cube of swarmbox.dev's hero: a swarm of square pixels flies in and assembles the logo, the four agents
/// last, and then it floats, the agents bobbing. A finger (or the pointer, on a desktop) pushes the pixels away; they
/// come back. Left alone for a few seconds it comes to rest, and asks for no frame until a touch wakes it. Under
/// reduced motion, or with [animate] false, it is the cube assembled and still. It never runs while its route is
/// hidden ([TickerMode]).
class SbSwarmCube extends StatefulWidget {
  const SbSwarmCube({super.key, this.size = 240, this.animate = true, this.semanticLabel});

  /// The square it is drawn in; the cube spans about 86 % of it.
  final double size;

  /// False: the cube assembled and still (a mark).
  final bool animate;

  /// What a screen reader says of it; null: nothing (it is decoration).
  final String? semanticLabel;

  @override
  State<SbSwarmCube> createState() => _SbSwarmCubeState();
}

class _SbSwarmCubeState extends State<SbSwarmCube> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _repaint = _Repaint();
  late _Swarm _swarm = _Swarm(widget.size, math.Random(7));
  Offset? _pointer;
  Duration _last = Duration.zero;
  double _behind = 0;

  bool get _moving => widget.animate && !MediaQuery.disableAnimationsOf(context);

  /// Whether the swarm is moving now: animated, and its route shown (a look inside for tests).
  @visibleForTesting
  bool get moving => _ticker.isTicking;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(SbSwarmCube old) {
    super.didUpdateWidget(old);
    if (old.size != widget.size) _swarm = _Swarm(widget.size, math.Random(7));
    _sync();
  }

  void _sync() {
    if (_moving) {
      if (!_ticker.isActive) {
        _last = Duration.zero;
        _ticker.start();
      }
    } else {
      if (_ticker.isActive) _ticker.stop();
      _swarm.assemble();
      _repaint.ping();
    }
  }

  void _tick(Duration elapsed) {
    // Fixed steps of 1/60 s, whatever the display's rate; at most a few after a stall, never a jump.
    _behind += (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    var steps = 0;
    while (_behind >= 1 / 60 && steps < 4) {
      _swarm.step(_pointer);
      _behind -= 1 / 60;
      steps++;
    }
    if (steps == 4) _behind = 0;
    if (steps > 0) _repaint.ping();
    // Assembled and untouched for a while: it rests (no frame, no battery) until a touch wakes it.
    if (_swarm.resting && _pointer == null) _ticker.stop();
  }

  void _point(Offset? at) {
    _pointer = _moving ? at : null;
    if (_pointer == null || _ticker.isActive) return;
    _swarm.wake();
    _last = Duration.zero;
    _behind = 0;
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget cube = SizedBox.square(
      dimension: widget.size,
      child: ClipRect(child: CustomPaint(painter: _SwarmPainter(_swarm, _repaint))),
    );
    if (widget.animate) {
      cube = MouseRegion(
        onHover: (e) => _point(e.localPosition),
        onExit: (_) => _point(null),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => _point(e.localPosition),
          onPointerMove: (e) => _point(e.localPosition),
          onPointerUp: (_) => _point(null),
          onPointerCancel: (_) => _point(null),
          child: cube,
        ),
      );
    }
    final label = widget.semanticLabel;
    return label == null ? ExcludeSemantics(child: cube) : Semantics(image: true, label: label, child: cube);
  }
}

class _Repaint extends ChangeNotifier {
  void ping() => notifyListeners();
}

class _SwarmPainter extends CustomPainter {
  _SwarmPainter(this.swarm, Listenable repaint) : super(repaint: repaint);

  final _Swarm swarm;

  /// One buffer of points per face, for the pixels in place and for those still on their way (drawn fainter).
  static final _counts = [for (var k = 0; k < _faces.length; k++) _targets.where((t) => t.face == k).length];
  final _placed = [for (final n in _counts) Float32List(n * 2)];
  final _flying = [for (final n in _counts) Float32List(n * 2)];

  @override
  void paint(Canvas canvas, Size size) {
    final placed = List.filled(_faces.length, 0);
    final flying = List.filled(_faces.length, 0);
    for (var i = 0; i < _targets.length; i++) {
      final face = _targets[i].face;
      if (swarm.arrived(i)) {
        _placed[face][placed[face]++] = swarm.x[i];
        _placed[face][placed[face]++] = swarm.y[i];
      } else {
        _flying[face][flying[face]++] = swarm.x[i];
        _flying[face][flying[face]++] = swarm.y[i];
      }
    }
    final paint = Paint()
      ..strokeCap = StrokeCap.square
      // A point with a square cap is a square as wide as the stroke: the pixel, 78 % of the grid's step.
      ..strokeWidth = math.max(2, _step * swarm.unit * 0.78);
    for (var k = 0; k < _faces.length; k++) {
      if (flying[k] > 0) {
        paint.color = _faces[k].color.withValues(alpha: 0.55);
        canvas.drawRawPoints(ui.PointMode.points, Float32List.sublistView(_flying[k], 0, flying[k]), paint);
      }
      if (placed[k] > 0) {
        paint.color = _faces[k].color;
        canvas.drawRawPoints(ui.PointMode.points, Float32List.sublistView(_placed[k], 0, placed[k]), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_SwarmPainter old) => old.swarm != swarm;
}

/// The SwarmBox cube, small and still, for a header or a list: the logo's eight polygons, drawn as vectors so it stays
/// crisp at any size (the site's favicon).
class SbCubeMark extends StatelessWidget {
  const SbCubeMark({super.key, this.size = 24, this.semanticLabel});

  final double size;

  /// What a screen reader says of it; null: nothing.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final mark = SizedBox.square(
      dimension: size,
      child: const CustomPaint(painter: _MarkPainter()),
    );
    final label = semanticLabel;
    return label == null ? ExcludeSemantics(child: mark) : Semantics(image: true, label: label, child: mark);
  }
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter({this.agentAlpha});

  /// Each agent's opacity (1–4), for the loader's sparks; null: all whole.
  final double Function(int agent)? agentAlpha;

  @override
  void paint(Canvas canvas, Size size) {
    // The logo spans 26 × 28 of its 32 grid, centred on (16, 16): scaled so its height fills the box.
    final s = size.shortestSide / 28;
    final paint = Paint()..isAntiAlias = true;
    for (final face in _faces) {
      final p = face.points;
      final path = Path()..moveTo((p[0] - 16) * s + size.width / 2, (p[1] - 16) * s + size.height / 2);
      for (var i = 2; i < p.length; i += 2) {
        path.lineTo((p[i] - 16) * s + size.width / 2, (p[i + 1] - 16) * s + size.height / 2);
      }
      path.close();
      final alpha = face.agent == 0 || agentAlpha == null ? 1.0 : agentAlpha!(face.agent);
      canvas.drawPath(path, paint..color = face.color.withValues(alpha: alpha));
      // The three faces meet edge to edge: a hairline of their own colour closes the seam antialiasing leaves.
      if (face.agent == 0 && face.color != SbBrand.ink) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.5
            ..color = face.color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => agentAlpha != null || old.agentAlpha != null;
}

/// The Studio's loader (its `.term-stage-loader`): the cube on its tile, floating, its agents blinking, over a track a
/// light sweeps along; [label] under it. Still under reduced motion.
class SbStageLoader extends StatefulWidget {
  const SbStageLoader({super.key, this.label});

  final String? label;

  @override
  State<SbStageLoader> createState() => _SbStageLoaderState();
}

class _SbStageLoaderState extends State<SbStageLoader> with SingleTickerProviderStateMixin {
  // One clock for every part: 6.6 s holds whole cycles of the float (2.2), the pulse (1.5 ≈), the sparks (1.8 ≈) and
  // the sweep (1.35 ≈) closely enough for the eye.
  late final AnimationController _t = AnimationController(vsync: this, duration: const Duration(milliseconds: 6600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _t.stop();
    } else if (!_t.isAnimating) {
      _t.repeat();
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  /// A CSS `steps(2, end)` blink of [period] seconds from [delay]: [high] the first half, [low] the second.
  static double _blink(double secs, double period, double delay, double high, double low) {
    final phase = ((secs - delay) % period) / period;
    return phase < 0.5 ? high : low;
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final label = widget.label;
    return Semantics(
      label: label,
      liveRegion: true,
      child: AnimatedBuilder(
        animation: _t,
        builder: (context, _) {
          final secs = _t.value * 6.6;
          final still = !_t.isAnimating;
          final lift = still ? 0.0 : -3 * (0.5 - 0.5 * math.cos(2 * math.pi * secs / 2.2));
          double alpha(int agent) => still
              ? 1
              : switch (agent) {
                  1 => _blink(secs, 1.5, 0, 1, 0.55),
                  2 => _blink(secs, 1.8, 0, 0.9, 0.2),
                  3 => _blink(secs, 1.8, 0.55, 0.9, 0.2),
                  _ => _blink(secs, 1.8, 1.1, 0.9, 0.2),
                };
          final sweep = (secs % 1.35) / 1.35;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.translate(
                offset: Offset(0, lift),
                child: Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: c.separatorStrong),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color.lerp(c.surfaceRaised, c.accent, 0.14)!, c.surface],
                    ),
                    boxShadow: [
                      const BoxShadow(color: Color(0x80000000), blurRadius: 44, offset: Offset(0, 18)),
                      BoxShadow(color: c.accent.withValues(alpha: 0.35), blurRadius: 32),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: SizedBox.square(
                    dimension: 38,
                    child: CustomPaint(painter: _MarkPainter(agentAlpha: alpha)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  width: 112,
                  height: 2,
                  child: ColoredBox(
                    color: const Color(0x14FFFFFF),
                    child: still
                        ? null
                        : FractionallySizedBox(
                            // translateX(-110%) to 330% of its own width (44% of the track): its left edge, as Alignment's x.
                            alignment: Alignment(
                              2 * (-0.484 + 1.936 * Curves.fastOutSlowIn.transform(sweep)) / 0.56 - 1,
                              0,
                            ),
                            widthFactor: 0.44,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    const Color(0x00000000),
                                    c.accentBright,
                                    SbBrand.agentCyan,
                                    const Color(0x00000000),
                                  ],
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              ),
              if (label != null) ...[
                const SizedBox(height: 12),
                ExcludeSemantics(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: SbTheme.mono(fontSize: 11, color: c.textDim),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
