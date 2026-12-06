import 'dart:math' as math;

import 'package:flutter/material.dart';
class FloatingLeaves extends StatefulWidget {
  const FloatingLeaves({super.key, this.count = 14});

  final int count;

  @override
  State<FloatingLeaves> createState() => _FloatingLeavesState();
}

class _FloatingLeavesState extends State<FloatingLeaves>
    with SingleTickerProviderStateMixin {
  static const _palette = <Color>[
    Color(0xFFFFFFFF),
    Color(0xFFFFFFFF),
    Color(0xFF8CE35B),
    Color(0xFF3CBE1E),
  ];

  late final AnimationController _controller;
  late final List<_Leaf> _leaves;

  @override
  void initState() {
    super.initState();
    final rnd = math.Random(11);
    _leaves = List.generate(widget.count, (i) {
      return _Leaf(
        x: rnd.nextDouble(),
        size: 8 + rnd.nextDouble() * 12,
        cycles: 1 + rnd.nextInt(3),
        phase: rnd.nextDouble(),
        sway: 10 + rnd.nextDouble() * 22,
        swayCycles: 1 + rnd.nextInt(2),
        spin: (rnd.nextBool() ? 1 : -1) * (1 + rnd.nextInt(2)),
        color: _palette[i % _palette.length],
        alpha: 0.35 + rnd.nextDouble() * 0.35,
      );
    });
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 24),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: IgnorePointer(
        child: ClipRect(
          child: CustomPaint(
            painter: _LeavesPainter(_leaves, _controller),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _Leaf {
  const _Leaf({
    required this.x,
    required this.size,
    required this.cycles,
    required this.phase,
    required this.sway,
    required this.swayCycles,
    required this.spin,
    required this.color,
    required this.alpha,
  });

  final double x;
  final double size;
  final int cycles;
  final double phase;
  final double sway;
  final int swayCycles;
  final int spin;
  final Color color;
  final double alpha;
}

class _LeavesPainter extends CustomPainter {
  _LeavesPainter(this.leaves, this.animation) : super(repaint: animation);

  final List<_Leaf> leaves;
  final Animation<double> animation;

  Path _leafPath(double s) {
    final p = Path()..moveTo(0, -s);
    p.quadraticBezierTo(s * 0.8, -s * 0.2, 0, s);
    p.quadraticBezierTo(-s * 0.8, -s * 0.2, 0, -s);
    p.close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final v = animation.value;

    for (final l in leaves) {
      final t = (v * l.cycles + l.phase) % 1.0;

      final y = -l.size + t * (size.height + l.size * 2);
      final x = l.x * size.width +
          math.sin(t * l.swayCycles * 2 * math.pi + l.phase * 2 * math.pi) *
              l.sway;
      final angle = t * l.spin * 2 * math.pi + l.phase * 2 * math.pi;

      final opacity = math.sin(t * math.pi) * l.alpha;

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);

      canvas.drawPath(
        _leafPath(l.size),
        Paint()..color = l.color.withAlpha((opacity * 255).round()),
      );
      canvas.drawLine(
        Offset(0, -l.size * 0.8),
        Offset(0, l.size * 0.9),
        Paint()
          ..color = const Color(0xFF000000).withAlpha((opacity * 60).round())
          ..strokeWidth = 1
          ..style = PaintingStyle.stroke,
      );

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _LeavesPainter oldDelegate) => false;
}