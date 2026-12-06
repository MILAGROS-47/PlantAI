import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:plantai/widgets/logotipo.dart';
import 'package:plantai/design_system.dart';

class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  static const _cooldownSeconds = 60;

  Timer? _poll;
  Timer? _cooldown;
  int _seconds = 0;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(
      const Duration(seconds: 4),
          (_) => _check(silent: true),
    );
  }

  @override
  void dispose() {
    _poll?.cancel();
    _cooldown?.cancel();
    super.dispose();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _check({bool silent = false}) async {
    if (_checking) return;
    _checking = true;
    try {
      await FirebaseAuth.instance.currentUser?.reload();
      final verified = FirebaseAuth.instance.currentUser?.emailVerified ?? false;
      if (verified) {
        await FirebaseAuth.instance.currentUser?.getIdToken(true);
      } else if (!silent) {
        _snack('Aún no está verificado. Revisa tu correo y la carpeta de spam.');
      }
    } on FirebaseAuthException catch (_) {
      if (!silent) _snack('No se pudo comprobar. Revisa tu conexión.');
    } finally {
      _checking = false;
    }
  }

  Future<void> _resend() async {
    try {
      await FirebaseAuth.instance.setLanguageCode('es');
      await FirebaseAuth.instance.currentUser?.sendEmailVerification();
      _snack('Correo reenviado.');
      _startCooldown();
    } on FirebaseAuthException catch (e) {
      _snack(
        e.code == 'too-many-requests'
            ? 'Demasiados intentos. Espera unos minutos.'
            : 'No se pudo reenviar el correo.',
      );
    }
  }

  void _startCooldown() {
    setState(() => _seconds = _cooldownSeconds);
    _cooldown?.cancel();
    _cooldown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_seconds <= 1) {
        timer.cancel();
        setState(() => _seconds = 0);
      } else {
        setState(() => _seconds--);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final email = FirebaseAuth.instance.currentUser?.email ?? '';

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const LogotipoPlantAI(height: 40),
                  const SizedBox(height: 28),
                  Icon(Icons.mark_email_unread_outlined,
                      size: 72, color: AppColors.green),
                  const SizedBox(height: 16),
                  Text(
                    'Verifica tu correo',
                    style: AppTypography.headlineSmall.copyWith(
                      color: AppColors.green,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Te enviamos un enlace a\n$email\nTócalo para activar tu cuenta.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Si no lo ves, revisa la carpeta de spam.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.black54, fontSize: 13),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: () => _check(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.onPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Ya verifiqué mi correo'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _seconds > 0 ? null : _resend,
                    child: Text(
                      _seconds > 0
                          ? 'Reenviar correo en $_seconds s'
                          : 'Reenviar correo',
                    ),
                  ),
                  TextButton(
                    onPressed: () => FirebaseAuth.instance.signOut(),
                    child: const Text('Usar otro correo'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}