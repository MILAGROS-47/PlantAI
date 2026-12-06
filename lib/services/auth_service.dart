import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'registro_actividad.dart';

const String _webClientId =
    '388231724540-rnm4ksldknicl759mkvlt6k83jojua2b.apps.googleusercontent.com';

class PasswordPolicy {
  static const int minLength = 6;
  static const int maxLength = 16;

  static final List<(String, bool Function(String))> reglas = [
    ('Entre $minLength y $maxLength caracteres', (p) => p.length >= minLength && p.length <= maxLength),
    ('Una letra mayúscula (A-Z)', (p) => RegExp(r'[A-Z]').hasMatch(p)),
    ('Una letra minúscula (a-z)', (p) => RegExp(r'[a-z]').hasMatch(p)),
    ('Un número (0-9)', (p) => RegExp(r'[0-9]').hasMatch(p)),
    ('Un carácter especial (por ejemplo ! @ # \$ % * . -)', (p) => RegExp(r'[^A-Za-z0-9\s]').hasMatch(p)),
  ];

  static List<String> faltantes(String password) =>
      [for (final r in reglas) if (!r.$2(password)) r.$1];

  static bool cumple(String password) => faltantes(password).isEmpty;
}

class EmailAuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<UserCredential> signIn(String email, String password) async {
    try {
      final c = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      RegistroActividad.info('Inicio de sesión', 'correo y contraseña');
      return c;
    } on FirebaseAuthException catch (e) {
      RegistroActividad.info('Inicio de sesión', 'rechazado (${e.code})');
      rethrow;
    }
  }

  Future<void> resetPassword(String email) async {
    await _auth.setLanguageCode('es');
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<bool> sendVerificationEmail(User user) async {
    try {
      await _auth.setLanguageCode('es');
      await user.sendEmailVerification();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> signOut() => _auth.signOut();

  static String message(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'Correo electrónico inválido';
      case 'user-disabled':
        return 'Esta cuenta está deshabilitada';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Correo o contraseña incorrectos';
      case 'email-already-in-use':
        return 'Ya existe una cuenta con este correo';
      case 'weak-password':
      case 'password-does-not-meet-requirements':
        return 'La contraseña debe tener entre ${PasswordPolicy.minLength} y '
            '${PasswordPolicy.maxLength} caracteres, con mayúscula, minúscula, '
            'número y un carácter especial';
      case 'network-request-failed':
        return 'Sin conexión. Revisa tu internet';
      case 'too-many-requests':
        return 'Demasiados intentos. Espera unos minutos';
      case 'operation-not-allowed':
        return 'Operación no permitida';
      default:
        return 'No se pudo completar. Inténtalo de nuevo';
    }
  }
}

class GoogleAuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static bool _initialized = false;

  Future<void> _ensureInitialized() async {
    if (!_initialized) {
      await GoogleSignIn.instance.initialize(
        serverClientId: _webClientId,
      );
      _initialized = true;
    }
  }

  Future<void> _saveUserToFirestore(User user) async {
    try {
      final ref = _firestore.collection('users').doc(user.uid);
      final doc = await ref.get().timeout(const Duration(seconds: 8));
      if (!doc.exists) {
        await ref.set({
          'displayName': user.displayName ?? 'Usuario',
          'email': user.email,
          'photoURL': user.photoURL ?? '',
          'createdAt': FieldValue.serverTimestamp(),
          'uid': user.uid,
        }).timeout(const Duration(seconds: 8));
      }
      debugPrint('GOOGLE: perfil guardado en Firestore');
    } catch (e) {
      debugPrint('GOOGLE: Firestore falló -> $e');
    }
  }

  Future<UserCredential> signInWithGoogle() async {
    try {
      debugPrint('GOOGLE: 1) initialize');
      await _ensureInitialized();

      debugPrint('GOOGLE: 2) authenticate (selector de cuentas)');
      final GoogleSignInAccount googleUser =
      await GoogleSignIn.instance.authenticate();

      final GoogleSignInAuthentication googleAuth = googleUser.authentication;
      debugPrint('GOOGLE: 3) cuenta elegida, idToken nulo = '
          '${googleAuth.idToken == null}');

      final OAuthCredential credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );

      debugPrint('GOOGLE: 4) signInWithCredential');
      final UserCredential userCredential =
      await _auth.signInWithCredential(credential);
      RegistroActividad.info('Inicio de sesión', 'Google');
      debugPrint('GOOGLE: 5) Firebase OK, uid = ${userCredential.user?.uid}');

      if (userCredential.user != null) {
        await _saveUserToFirestore(userCredential.user!);
      }

      debugPrint('GOOGLE: 6) terminado');
      return userCredential;
    } on GoogleSignInException catch (e) {
      debugPrint('GOOGLE: GoogleSignInException ${e.code} ${e.description}');
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw Exception('Inicio de sesión cancelado');
      }
      throw Exception('Error al iniciar sesión con Google: ${e.description}');
    } on FirebaseAuthException catch (e) {
      debugPrint('GOOGLE: FirebaseAuthException ${e.code} ${e.message}');
      String message = 'Error al iniciar sesión con Google';
      if (e.code == 'account-exists-with-different-credential') {
        message = 'Ya existe una cuenta con este correo';
      } else if (e.code == 'invalid-credential') {
        message = 'Credencial inválida';
      }
      throw Exception(message);
    } catch (e) {
      debugPrint('GOOGLE: error inesperado $e');
      if (e.toString().contains('cancelado')) rethrow;
      throw Exception('Error: ${e.toString()}');
    }
  }

  Future<void> signOut() async {
    try {
      await _ensureInitialized();
      await GoogleSignIn.instance.signOut();
    } catch (e) {
      debugPrint('LOGOUT: Google no se pudo cerrar (se ignora) -> $e');
    } finally {
      await _auth.signOut();
    }
  }
}

Future<void> cerrarSesion(BuildContext context) async {
  final confirmar = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.logout_rounded, size: 36, color: Color(0xFFA43010)),
      title: const Text('¿Cerrar sesión?'),
      content: const Text('Para volver a entrar necesitarás tu correo y contraseña, o tu cuenta de Google.',
          style: TextStyle(fontSize: 15, height: 1.4)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFA43010)),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Cerrar sesión'),
        ),
      ],
    ),
  );
  if (confirmar != true || !context.mounted) return;

  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await GoogleAuthService().signOut();
    navigator.popUntil((route) => route.isFirst);
  } catch (e) {
    debugPrint('LOGOUT: error -> $e');
    messenger.showSnackBar(const SnackBar(
      content: Text('No se pudo cerrar sesión. Inténtalo de nuevo'),
      backgroundColor: Color(0xFFA43010),
    ));
  }
}
