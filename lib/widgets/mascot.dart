import 'dart:math' as math;

import 'package:flutter/material.dart';

/// AskOptSam's living mascot: Onee, a blue cone with one big eye that floats,
/// blinks, looks around and hops when tapped.
///
/// The proportions come from `assets/avatar/onee.avatar.json`, exported from
/// Bible Strong Avatar Lab (`cone` 250 x 182 x 225, eye shift 0.2045). The
/// colours are the app's own: blue for the body, navy for the pupil.
class Mascot extends StatelessWidget {
  const Mascot({
    super.key,
    this.height = 150,
    this.thinking = false,
    this.onTap,
  });

  final double height;
  final bool thinking;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final frozen = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return RepaintBoundary(
      child: SizedBox(
        width: height * 0.727,
        height: height,
        child: _MascotView(thinking: thinking, frozen: frozen, onTap: onTap),
      ),
    );
  }
}

class _MascotView extends StatefulWidget {
  const _MascotView({
    required this.thinking,
    required this.frozen,
    this.onTap,
  });

  final bool thinking;
  final bool frozen;
  final VoidCallback? onTap;

  @override
  State<_MascotView> createState() => _MascotViewState();
}

class _MascotViewState extends State<_MascotView>
    with TickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  late final AnimationController _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );

  @override
  void initState() {
    super.initState();
    if (!widget.frozen) _clock.repeat();
  }

  @override
  void didUpdateWidget(_MascotView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.frozen && _clock.isAnimating) {
      _clock.stop();
    } else if (!widget.frozen && !_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    _hop.dispose();
    super.dispose();
  }

  void _tap() {
    if (!widget.frozen) _hop.forward(from: 0);
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _tap,
      behavior: HitTestBehavior.opaque,
      child: Semantics(
        button: widget.onTap != null,
        child: AnimatedBuilder(
          animation: Listenable.merge([_clock, _hop]),
          builder: (context, _) => CustomPaint(
            painter: _OneePainter(
              seconds: _clock.value * 12,
              hop: _hop.value,
              thinking: widget.thinking,
              frozen: widget.frozen,
            ),
          ),
        ),
      ),
    );
  }
}

class _OneePainter extends CustomPainter {
  _OneePainter({
    required this.seconds,
    required this.hop,
    required this.thinking,
    required this.frozen,
  });

  final double seconds;
  final double hop;
  final bool thinking;
  final bool frozen;

  static const _blue = Color(0xFF0A5FF2);
  static const _cyan = Color(0xFF2CA9F2);
  static const _navy = Color(0xFF0B1229);
  static const _white = Color(0xFFFFFFFF);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final t = frozen ? 0.0 : seconds;

    // Float all the time, and hop on a tap.
    final float = math.sin(t * math.pi * 2 / 6) * h * 0.018;
    final jump = -math.sin(math.pi * hop) * h * 0.09;

    canvas.save();
    canvas.translate(0, float + jump);
    _shadow(canvas, w, h, lift: jump);
    _cone(canvas, w, h);
    _eye(canvas, w, h, t);
    if (thinking) _thoughts(canvas, w, h, t);
    canvas.restore();
  }

  void _shadow(Canvas canvas, double w, double h, {required double lift}) {
    final fade = (1 - (lift.abs() / (h * 0.09)) * 0.5).clamp(0.4, 1.0);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w / 2, h * 0.95),
        width: w * 0.62,
        height: h * 0.07,
      ),
      Paint()..color = _navy.withValues(alpha: 0.10 * fade),
    );
  }

  /// A cone as the Lab draws it: a round tip over an elliptic base.
  void _cone(Canvas canvas, double w, double h) {
    final tip = Offset(w / 2, h * 0.14);
    final base = Offset(w / 2, h * 0.86);
    final rx = w * 0.40;
    final ry = w * 0.09;
    final tipRadius = w * 0.06;

    final body = Path()
      ..moveTo(base.dx - rx, base.dy)
      ..quadraticBezierTo(tip.dx - rx * 0.18, tip.dy + tipRadius * 2.2,
          tip.dx - tipRadius, tip.dy + tipRadius * 0.4)
      ..arcToPoint(
        Offset(tip.dx + tipRadius, tip.dy + tipRadius * 0.4),
        radius: Radius.circular(tipRadius),
      )
      ..quadraticBezierTo(tip.dx + rx * 0.18, tip.dy + tipRadius * 2.2,
          base.dx + rx, base.dy)
      ..arcToPoint(
        Offset(base.dx - rx, base.dy),
        radius: Radius.elliptical(rx, ry),
        clockwise: false,
      )
      ..close();

    final rect = Rect.fromLTRB(w * 0.08, h * 0.10, w * 0.92, h * 0.90);
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_cyan, _blue],
        ).createShader(rect),
    );

    // The round base of a cone, a touch darker so it reads as 3D.
    canvas.drawOval(
      Rect.fromCenter(center: base, width: rx * 2, height: ry * 2),
      Paint()..color = _blue,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: base.translate(0, -ry * 0.25),
        width: rx * 1.7,
        height: ry * 1.2,
      ),
      Paint()..color = _cyan.withValues(alpha: 0.45),
    );

    // A soft rim light down the left side.
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.012
        ..color = _white.withValues(alpha: 0.22),
    );
  }

  void _eye(Canvas canvas, double w, double h, double t) {
    // shiftY 0.2045 of the head radius, from the exported file.
    final center = Offset(
      w / 2 + math.sin(t * 0.9) * w * 0.035,
      h * 0.44 + h * 0.2045 * 0.35,
    );
    final r = w * 0.215;

    canvas.drawCircle(center, r, Paint()..color = _white);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.008
        ..color = _navy.withValues(alpha: 0.08),
    );

    final look = Offset(math.sin(t * 0.9), thinking ? -0.45 : math.cos(t * 0.6));
    final iris = center + look * (r * 0.28);
    canvas.drawCircle(
      iris,
      r * 0.60,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.4),
          radius: 0.9,
          colors: const [Color(0xFF7FD4FF), _cyan, _blue],
        ).createShader(Rect.fromCircle(center: iris, radius: r * 0.60)),
    );
    canvas.drawCircle(iris, r * 0.27, Paint()..color = _navy);
    canvas.drawCircle(
      iris.translate(r * 0.16, -r * 0.16),
      r * 0.10,
      Paint()..color = _white,
    );
    canvas.drawCircle(
      iris.translate(-r * 0.14, r * 0.18),
      r * 0.045,
      Paint()..color = _white.withValues(alpha: 0.85),
    );

    // Blink: the lid comes down from the top of the eye, in the body colour.
    final blink = _blink(t);
    if (blink > 0.01) {
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: center, radius: r)));
      canvas.drawRect(
        Rect.fromLTRB(
          center.dx - r,
          center.dy - r,
          center.dx + r,
          center.dy - r + 2 * r * blink,
        ),
        Paint()..color = _blue,
      );
      canvas.drawLine(
        Offset(center.dx - r, center.dy - r + 2 * r * blink),
        Offset(center.dx + r, center.dy - r + 2 * r * blink),
        Paint()
          ..color = _navy.withValues(alpha: 0.35)
          ..strokeWidth = w * 0.006,
      );
      canvas.restore();
    }
  }

  double _blink(double t) {
    final phase = (t * 0.75) % 1;
    if (phase > 0.08) return 0;
    return math.sin(phase / 0.08 * math.pi).abs();
  }

  void _thoughts(Canvas canvas, double w, double h, double t) {
    for (var i = 0; i < 3; i++) {
      final p = (t * 0.8 + i / 3) % 1;
      canvas.drawCircle(
        Offset(w * (0.72 + i * 0.08), h * (0.16 - p * 0.06)),
        w * (0.018 + 0.012 * i) * (1 - p * 0.5),
        Paint()..color = _navy.withValues(alpha: (1 - p) * 0.45),
      );
    }
  }

  @override
  bool shouldRepaint(_OneePainter oldDelegate) =>
      oldDelegate.seconds != seconds ||
      oldDelegate.hop != hop ||
      oldDelegate.thinking != thinking ||
      oldDelegate.frozen != frozen;
}
