import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:plantai/services/auth_gate.dart';

class IntroGate extends StatefulWidget {
  const IntroGate({super.key});

  @override
  State<IntroGate> createState() => _IntroGateState();
}

class _IntroGateState extends State<IntroGate> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      child: _done
          ? const AuthGate(key: ValueKey('gate'))
          : LogoIntroScreen(
              key: const ValueKey('intro'),
              onFinished: () {
                if (mounted) setState(() => _done = true);
              },
            ),
    );
  }
}

class LogoIntroScreen extends StatefulWidget {
  final VoidCallback onFinished;

  const LogoIntroScreen({super.key, required this.onFinished});

  @override
  State<LogoIntroScreen> createState() => _LogoIntroScreenState();
}

class _LogoIntroScreenState extends State<LogoIntroScreen> with SingleTickerProviderStateMixin {

  static const int _totalMs = 3000;
  static const int _jumpEndMs = 1100;
  static const int _typeStartMs = 1250;
  static const int _letterMs = 110;
  static const double _jumpHeight = 260;

  static const String _word = 'PlantAI';
  static const Color _green = Color(0xFF3CBE1E);
  static const Color _orange = Color(0xFFEF4600);

  late final AnimationController _controller;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _totalMs),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _finish();
      });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.of(context).disableAnimations) {
        _controller.value = 1;
        _finish();
      } else {
        _controller.forward();
      }
    });
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    Future.delayed(const Duration(milliseconds: 250), () {
      if (mounted) widget.onFinished();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double get _ms => _controller.value * _totalMs;

  double get _jumpT => (_ms / _jumpEndMs).clamp(0.0, 1.0);

  double get _logoOffsetY => -_jumpHeight * (1 - Curves.bounceOut.transform(_jumpT));

  double get _squash {
    const impactos = [0.364, 0.727, 0.909];
    const fuerza = [0.18, 0.09, 0.04];
    const ancho = 0.06;
    var s = 0.0;
    for (var i = 0; i < impactos.length; i++) {
      final d = (_jumpT - impactos[i]).abs();
      if (d < ancho) s = math.max(s, fuerza[i] * math.cos(d / ancho * math.pi / 2));
    }
    return s;
  }

  Widget _buildLogo(double size) {
    final s = _squash;
    return Transform.translate(
      offset: Offset(0, _logoOffsetY),
      child: Transform(
        alignment: Alignment.bottomCenter,
        transform: Matrix4.diagonal3Values(1 + s, 1 - s, 1),
        child: Opacity(
          opacity: (_jumpT / 0.12).clamp(0.0, 1.0),
          child: Image.asset(
            'assets/images/logo_plantai.png',
            width: size,
            height: size,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }

  Widget _buildShadow(double size) {
    final cercania = 1 - (-_logoOffsetY / _jumpHeight).clamp(0.0, 1.0);
    return Opacity(
      opacity: 0.18 * cercania * (_jumpT > 0 ? 1 : 0),
      child: Container(
        width: size * (0.35 + 0.35 * cercania),
        height: 10,
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(50),
        ),
      ),
    );
  }

  Widget _buildTypewriter() {
    final int escrito = _ms < _typeStartMs
        ? 0
        : (((_ms - _typeStartMs) / _letterMs).floor() + 1).clamp(0, _word.length).toInt();
    final terminado = escrito == _word.length;

    final parpadeo = ((_ms / 400).floor() % 2) == 0;
    final cursorVisible = _ms >= _typeStartMs - 300 && (!terminado || parpadeo);

    const estilo = TextStyle(
      fontFamily: 'Inter',
      fontSize: 44,
      height: 1.1,
      fontWeight: FontWeight.w800,
      letterSpacing: 1,
    );

    return Stack(
      alignment: Alignment.centerLeft,
      children: [
        Opacity(
          opacity: 0,
          child: Text.rich(TextSpan(style: estilo, children: [
            TextSpan(text: _word),
            const TextSpan(text: '|'),
          ])),
        ),
        Text.rich(
          TextSpan(
            style: estilo,
            children: [
              for (var i = 0; i < escrito; i++)
                TextSpan(text: _word[i], style: TextStyle(color: i >= 5 ? _orange : _green)),
              TextSpan(
                text: '|',
                style: TextStyle(
                  color: cursorVisible ? Colors.black54 : Colors.transparent,
                  fontWeight: FontWeight.w300,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final logoSize = math.min(size.width * 0.45, 220.0);

    return Scaffold(
      backgroundColor: Colors.white,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _finish,
        child: Center(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildLogo(logoSize),
                const SizedBox(height: 6),
                _buildShadow(logoSize),
                const SizedBox(height: 22),
                _buildTypewriter(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
