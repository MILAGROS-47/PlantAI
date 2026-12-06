import 'package:plantai/screens/loading_screen.dart';
import 'package:plantai/screens/register_screen.dart';
import 'package:plantai/services/auth_service.dart';
import 'package:plantai/design_system.dart';
import 'package:plantai/widgets/floating_leaves.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:plantai/widgets/logotipo.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class AnimatedLogo extends StatefulWidget {
  final String imagePath;
  final double size;

  const AnimatedLogo({
    super.key,
    required this.imagePath,
    this.size = 120,
  });

  @override
  State<AnimatedLogo> createState() => _AnimatedLogoState();
}

class _AnimatedLogoState extends State<AnimatedLogo> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);

    _scaleAnimation = Tween<double>(begin: 0.95, end: 1.05).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scaleAnimation,
      child: Image.asset(
        widget.imagePath,
        height: widget.size,
        fit: BoxFit.contain,
      ),
    );
  }
}

class _SignInScreenState extends State<SignInScreen> with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  final _emailAuthService = EmailAuthService();
  final _googleAuthService = GoogleAuthService();
  bool _isLoading = false;
  late AnimationController _animationController;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _animationController.forward();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate()) return;

    final navigator = Navigator.of(context);

    setState(() => _isLoading = true);
    navigator.push(
      MaterialPageRoute(
        builder: (_) => const LoadingScreen(message: 'Iniciando sesión...'),
      ),
    );

    try {
      await _emailAuthService.signIn(
        _emailController.text,
        _passwordController.text,
      );
      navigator.popUntil((route) => route.isFirst);
    } on FirebaseAuthException catch (e) {
      navigator.pop();
      _showMessage(EmailAuthService.message(e));
    } catch (_) {
      navigator.pop();
      _showMessage('No se pudo iniciar sesión. Inténtalo de nuevo');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: AppColors.darkAccent,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  static const String _remitenteFirebase = 'noreply@plantai-45cee.firebaseapp.com';

  Future<void> _forgotPassword() async {
    final emailCtrl = TextEditingController(text: _emailController.text.trim());

    final email = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Recuperar contraseña'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Te enviaremos un enlace a tu correo para que crees una nueva contraseña.'),
          const SizedBox(height: 12),
          TextField(
            controller: emailCtrl,
            keyboardType: TextInputType.emailAddress,
            autofocus: emailCtrl.text.isEmpty,
            decoration: const InputDecoration(labelText: 'Correo electrónico', border: OutlineInputBorder()),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, emailCtrl.text.trim()),
            child: const Text('Enviar enlace'),
          ),
        ],
      ),
    );
    emailCtrl.dispose();
    if (email == null || !mounted) return;

    if (email.isEmpty || !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      _showMessage('Escribe un correo válido');
      return;
    }

    await _enviarEnlace(email);
  }

  Future<void> _enviarEnlace(String email) async {
    try {
      await _emailAuthService.resetPassword(email);
      debugPrint('RESET: enlace solicitado para $email');
      if (!mounted) return;
      _mostrarEnlaceEnviado(email);
    } on FirebaseAuthException catch (e) {
      debugPrint('RESET: FirebaseAuthException ${e.code} ${e.message}');
      if (!mounted) return;
      if (e.code == 'user-not-found') {
        _showMessage('No hay una cuenta con ese correo. Revisa que esté bien escrito o crea una cuenta.');
      } else {
        _showMessage(EmailAuthService.message(e));
      }
    } catch (e) {
      debugPrint('RESET: error inesperado $e');
      if (mounted) _showMessage('No se pudo enviar el correo. Revisa tu conexión e inténtalo de nuevo.');
    }
  }

  void _mostrarEnlaceEnviado(String email) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.mark_email_read_outlined, color: AppColors.primary, size: 40),
        title: const Text('Revisa tu correo'),
        content: Text(
          'Si $email tiene una cuenta con contraseña, te llegará un enlace en unos minutos.\n\n'
          '• Si no lo ves, busca en Spam o Promociones. El correo llega de $_remitenteFirebase.\n'
          '• Si creaste tu cuenta con Google, no tienes contraseña: entra con el botón de Google.\n'
          '• El enlace vence en 1 hora y solo sirve una vez.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _enviarEnlace(email);
            },
            child: const Text('Reenviar'),
          ),
          ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Entendido')),
        ],
      ),
    );
  }

  Future<void> _signInWithGoogle() async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    navigator.push(
      MaterialPageRoute(
        builder: (_) => const LoadingScreen(message: 'Iniciando con Google...'),
      ),
    );

    try {
      await _googleAuthService.signInWithGoogle();
      navigator.popUntil((route) => route.isFirst);
    } catch (e) {
      navigator.pop();
      if (!e.toString().contains('cancelado')) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.darkAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                height: size.height * 0.26,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.accent, AppColors.darkAccent],
                  ),
                ),
                child: Stack(
                  children: [
                    const Positioned.fill(child: FloatingLeaves()),
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const LogotipoEnTarjeta(height: 44),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20.0),
                child: Container(
                  transform: Matrix4.translationValues(0.0, -28.0, 0.0),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: DesignTokens.elevation4,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Iniciar Sesión',
                          style: AppTypography.headlineMedium.copyWith(color: AppColors.green),
                        ),
                        const SizedBox(height: 12),

                        Text(
                          'Accede para diagnosticar enfermedades en cultivos de papa',
                          style: AppTypography.bodySmall,
                        ),
                        const SizedBox(height: 20),

                        SizedBox(
                          height: 50,
                          child: OutlinedButton.icon(
                            onPressed: _signInWithGoogle,
                            icon: Image.asset(
                              'assets/images/google-logo.png',
                              height: 20,
                              width: 20,
                            ),
                            label: Text(
                              'Continuar con Google',
                              style: AppTypography.button.copyWith(color: AppColors.deepGreen),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: AppColors.surfaceVariant, width: 1.4),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              backgroundColor: Colors.white,
                            ),
                          ),
                        ),

                        const SizedBox(height: 20),

                        Row(
                          children: [
                            Expanded(child: Divider(color: AppColors.surfaceVariant, thickness: 1.2)),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              child: Text(
                                'o con tu correo',
                                style: AppTypography.caption.copyWith(color: Colors.grey.shade500),
                              ),
                            ),
                            Expanded(child: Divider(color: AppColors.surfaceVariant, thickness: 1.2)),
                          ],
                        ),

                        const SizedBox(height: 18),

                        TextFormField(
                          controller: _emailController,
                          decoration: DesignTokens.inputDecoration(
                            label: 'Correo',
                            prefix: const Icon(Icons.email_outlined, color: AppColors.green),
                          ),
                          keyboardType: TextInputType.emailAddress,
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          onChanged: (_) => setState(() {}),
                          validator: (value) {
                            if (value == null || value.isEmpty) return 'Por favor ingrese su correo';
                            if (!value.contains('@')) return 'Por favor ingrese un correo válido';
                            return null;
                          },
                        ),

                        const SizedBox(height: 12),

                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          decoration: DesignTokens.inputDecoration(
                            label: 'Contraseña',
                            prefix: const Icon(Icons.lock_outline, color: AppColors.green),
                          ).copyWith(
                            suffixIcon: IconButton(
                              iconSize: 28,
                              padding: const EdgeInsets.all(10),
                              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                              color: AppColors.green,
                              tooltip: _obscurePassword ? 'Mostrar contraseña' : 'Ocultar contraseña',
                              icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility),
                              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                            ),
                          ),
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          onChanged: (_) => setState(() {}),
                          validator: (value) {
                            if (value == null || value.isEmpty) return 'Por favor ingrese su contraseña';
                            if (value.length < 6) return 'La contraseña debe tener al menos 6 caracteres';
                            return null;
                          },
                        ),
                        const SizedBox(height: 8),

                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _forgotPassword,
                            child: const Text(
                              '¿Olvidó su contraseña?',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 8),

                        SizedBox(
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _signIn,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.onPrimary,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              textStyle: AppTypography.button,
                            ),
                            child: _isLoading
                                ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            )
                                : const Text('Iniciar Sesión'),
                          ),
                        ),

                        const SizedBox(height: 12),

                        SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SignUpScreen())),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: AppColors.primary, width: 1.6),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              foregroundColor: AppColors.primary,
                              textStyle: AppTypography.button,
                            ),
                            child: const Text('Crear Cuenta'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}