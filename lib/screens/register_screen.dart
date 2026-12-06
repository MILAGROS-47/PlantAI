import 'package:plantai/screens/loading_screen.dart';
import 'package:plantai/services/auth_service.dart';
import 'package:plantai/services/email_checker.dart';
import 'package:plantai/design_system.dart';
import 'package:plantai/widgets/floating_leaves.dart';
import 'package:flutter/material.dart';
import 'package:plantai/widgets/logotipo.dart';
import 'package:plantai/screens/terminos_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _auth = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;
  final _googleAuthService = GoogleAuthService();
  final _emailAuthService = EmailAuthService();

  bool _isLoading = false;
  bool _terminosOk = false;
  bool _privacidadOk = false;

  bool get _acceptTerms => _terminosOk && _privacidadOk;

  Future<void> _abrirDocumento(DocumentoLegal doc) async {
    final acepto = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => TerminosScreen(documento: doc)),
    );
    if (acepto != true || !mounted) return;
    setState(() {
      if (doc == DocumentoLegal.terminos) {
        _terminosOk = true;
      } else {
        _privacidadOk = true;
      }
    });
  }

  Future<void> _abrirTerminos() async {
    if (!_terminosOk) {
      await _abrirDocumento(DocumentoLegal.terminos);
    } else if (!_privacidadOk) {
      await _abrirDocumento(DocumentoLegal.privacidad);
    }
  }

  Widget _filaDocumento(DocumentoLegal doc, String titulo, IconData icono, bool ok) {
    return Material(
      color: ok ? const Color(0xFFE8F5E1) : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _abrirDocumento(doc),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: ok ? AppColors.primary : Colors.grey.shade300, width: ok ? 1.5 : 1),
          ),
          child: Row(children: [
            Icon(icono, color: AppColors.deepGreen, size: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.deepGreen)),
                const SizedBox(height: 2),
                Text(ok ? 'Leído y aceptado' : 'Toca para leer',
                    style: TextStyle(fontSize: 13, color: ok ? AppColors.deepGreen : AppColors.accent, fontWeight: FontWeight.w600)),
              ]),
            ),
            Icon(ok ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
                color: ok ? AppColors.primary : Colors.grey, size: 28),
          ]),
        ),
      ),
    );
  }
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeIn),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animationController, curve: Curves.easeOut));

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _saveUserToFirestore(User user) async {
    try {
      await _firestore.collection('users').doc(user.uid).set({
        'displayName': user.displayName ?? _usernameController.text.trim(),
        'email': user.email,
        'photoURL': user.photoURL ?? '',
        'createdAt': FieldValue.serverTimestamp(),
        'uid': user.uid,
        'username': _usernameController.text.trim(),
        'terminosAceptados': true,
        'terminosVersion': kVersionTerminos,
        'terminosAceptadosEn': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al guardar datos: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _signUp() async {
    if (!_acceptTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Primero lee y acepta los dos documentos'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      _abrirTerminos();
      return;
    }

    if (_formKey.currentState!.validate()) {
      setState(() => _isLoading = true);

      final emailError = await EmailChecker.check(_emailController.text);
      if (emailError != null) {
        if (mounted) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(emailError),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }

      try {
        if (mounted) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const LoadingScreen(message: 'Creando cuenta...'),
            ),
          );
        }

        await _auth.setLanguageCode('es');

        final userCredential = await _auth.createUserWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );

        await userCredential.user?.updateDisplayName(_usernameController.text.trim());

        final newUser = userCredential.user;
        if (newUser != null) {
          await _saveUserToFirestore(newUser);
          await _emailAuthService.sendVerificationEmail(newUser);
        }

        if (mounted) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      } on FirebaseAuthException catch (e) {
        if (mounted) Navigator.of(context).pop();
        final message = EmailAuthService.message(e);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(message),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (e) {
        if (mounted) Navigator.of(context).pop();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error inesperado: $e'),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _signUpWithGoogle() async {
    try {
      if (mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const LoadingScreen(message: 'Iniciando con Google...'),
          ),
        );
      }
      await _googleAuthService.signInWithGoogle();
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      if (mounted) Navigator.of(context).pop();
      if (mounted && !e.toString().toLowerCase().contains('cancelado')) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Widget _buildRequisitosPassword() {
    final password = _passwordController.text;
    final empezo = password.isNotEmpty;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Tu contraseña debe tener:',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.black87)),
        const SizedBox(height: 6),
        for (final regla in PasswordPolicy.reglas)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(children: [
              Icon(
                regla.$2(password)
                    ? Icons.check_circle
                    : (empezo ? Icons.cancel_outlined : Icons.radio_button_unchecked),
                size: 16,
                color: regla.$2(password)
                    ? AppColors.primary
                    : (empezo ? AppColors.accent : Colors.grey),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(regla.$1,
                    style: TextStyle(
                      fontSize: 12,
                      color: regla.$2(password) ? AppColors.deepGreen : Colors.black87,
                    )),
              ),
            ]),
          ),
      ]),
    );
  }

  InputDecoration _buildInputDecoration(String label, IconData icon, {bool isPassword = false, VoidCallback? onSuffixTap}) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: AppColors.green),
      suffixIcon: isPassword
          ? IconButton(
        icon: Icon(
          _obscurePassword ? Icons.visibility_off : Icons.visibility,
          color: AppColors.green.withValues(alpha: 0.6),
        ),
        onPressed: onSuffixTap,
      )
          : null,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.green.withValues(alpha: 0.3)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.green, width: 2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.green.withValues(alpha: 0.3)),
      ),
      labelStyle: TextStyle(color: AppColors.green.withValues(alpha: 0.7)),
      floatingLabelStyle: TextStyle(color: AppColors.green),
    );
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
                height: size.height * 0.24,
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
                          const LogotipoEnTarjeta(height: 40),
                          const SizedBox(height: 10),
                          Text(
                            '¡Bienvenido!',
                            style: AppTypography.headlineSmall.copyWith(
                              color: AppColors.onPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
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
                          'Crea tu cuenta',
                          style: AppTypography.headlineSmall.copyWith(
                            color: AppColors.green,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 18),

                        SizedBox(
                          height: 50,
                          child: OutlinedButton.icon(
                            onPressed: _signUpWithGoogle,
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

                        const SizedBox(height: 20),

                        SlideTransition(
                          position: _slideAnimation,
                          child: FadeTransition(
                            opacity: _fadeAnimation,
                            child: TextFormField(
                              controller: _usernameController,
                              decoration: _buildInputDecoration(
                                'Usuario',
                                Icons.account_circle_outlined,
                              ),
                              autovalidateMode: AutovalidateMode.onUserInteraction,
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return 'Por favor ingrese un nombre de usuario';
                                }
                                if (value.length < 3) {
                                  return 'El usuario debe tener al menos 3 caracteres';
                                }
                                if (!RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(value)) {
                                  return 'Solo se permiten letras, números y guiones bajos';
                                }
                                return null;
                              },
                            ),
                          ),
                        ),

                        const SizedBox(height: 16),

                        SlideTransition(
                          position: _slideAnimation,
                          child: FadeTransition(
                            opacity: _fadeAnimation,
                            child: TextFormField(
                              controller: _emailController,
                              decoration: _buildInputDecoration(
                                'Correo electrónico',
                                Icons.email_outlined,
                              ),
                              keyboardType: TextInputType.emailAddress,
                              autovalidateMode: AutovalidateMode.onUserInteraction,
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return 'Por favor ingrese su correo';
                                }
                                if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(value)) {
                                  return 'Por favor ingrese un correo válido';
                                }
                                return null;
                              },
                            ),
                          ),
                        ),

                        const SizedBox(height: 16),

                        SlideTransition(
                          position: _slideAnimation,
                          child: FadeTransition(
                            opacity: _fadeAnimation,
                            child: TextFormField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              decoration: _buildInputDecoration(
                                'Contraseña',
                                Icons.lock_outline,
                                isPassword: true,
                                onSuffixTap: () => setState(() => _obscurePassword = !_obscurePassword),
                              ),
                              autovalidateMode: AutovalidateMode.onUserInteraction,
                              maxLength: PasswordPolicy.maxLength,
                              onChanged: (_) => setState(() {}),
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return 'Por favor ingrese una contraseña';
                                }
                                final faltan = PasswordPolicy.faltantes(value);
                                if (faltan.isNotEmpty) {
                                  return 'La contraseña no cumple los requisitos';
                                }
                                return null;
                              },
                            ),
                          ),
                        ),

                        const SizedBox(height: 4),
                        _buildRequisitosPassword(),

                        const SizedBox(height: 16),

                        SlideTransition(
                          position: _slideAnimation,
                          child: FadeTransition(
                            opacity: _fadeAnimation,
                            child: TextFormField(
                              controller: _confirmPasswordController,
                              obscureText: _obscureConfirmPassword,
                              decoration: _buildInputDecoration(
                                'Confirmar contraseña',
                                Icons.lock_outline,
                                isPassword: true,
                                onSuffixTap: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
                              ),
                              autovalidateMode: AutovalidateMode.onUserInteraction,
                              validator: (value) {
                                if (value == null || value.isEmpty) {
                                  return 'Por favor confirme su contraseña';
                                }
                                if (value != _passwordController.text) {
                                  return 'Las contraseñas no coinciden';
                                }
                                return null;
                              },
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        SlideTransition(
                          position: _slideAnimation,
                          child: FadeTransition(
                            opacity: _fadeAnimation,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Antes de crear tu cuenta, lee estos dos documentos:',
                                    style: TextStyle(fontSize: 14, color: Colors.black87, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 10),
                                _filaDocumento(DocumentoLegal.terminos, 'Términos y Condiciones',
                                    Icons.description_outlined, _terminosOk),
                                const SizedBox(height: 12),
                                _filaDocumento(DocumentoLegal.privacidad, 'Política de Privacidad',
                                    Icons.privacy_tip_outlined, _privacidadOk),
                                const SizedBox(height: 14),
                                InkWell(
                                  onTap: _acceptTerms ? null : _abrirTerminos,
                                  borderRadius: BorderRadius.circular(8),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      Transform.scale(
                                        scale: 1.2,
                                        child: Checkbox(
                                          value: _acceptTerms,
                                          onChanged: _acceptTerms ? null : (_) => _abrirTerminos(),
                                          activeColor: AppColors.primary,
                                          fillColor: _acceptTerms
                                              ? const WidgetStatePropertyAll(AppColors.primary)
                                              : null,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _acceptTerms
                                              ? 'Estoy conforme con los Términos y Condiciones y la Política de Privacidad'
                                              : 'Se marcará solo cuando aceptes los dos documentos',
                                          style: TextStyle(
                                            fontSize: 14,
                                            height: 1.35,
                                            color: _acceptTerms ? Colors.black87 : Colors.black54,
                                            fontWeight: _acceptTerms ? FontWeight.w600 : FontWeight.normal,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        SlideTransition(
                          position: _slideAnimation,
                          child: FadeTransition(
                            opacity: _fadeAnimation,
                            child: SizedBox(
                              height: 54,
                              child: ElevatedButton(
                                onPressed: _isLoading ? null : _signUp,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: AppColors.onPrimary,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  elevation: 4,
                                  shadowColor: AppColors.primary.withValues(alpha: 0.3),
                                ),
                                child: _isLoading
                                    ? SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.onPrimary),
                                  ),
                                )
                                    : Text(
                                  'Crear Cuenta',
                                  style: AppTypography.button.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        SlideTransition(
                          position: _slideAnimation,
                          child: FadeTransition(
                            opacity: _fadeAnimation,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Text(
                                  '¿Ya tienes cuenta?',
                                  style: TextStyle(
                                    color: Colors.black87,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TextButton(
                                  onPressed: () => Navigator.of(context).pop(),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                  ),
                                  child: Text(
                                    'Iniciar Sesión',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}