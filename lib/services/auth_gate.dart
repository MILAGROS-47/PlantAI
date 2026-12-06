import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:plantai/screens/home_screen.dart';
import 'package:plantai/screens/loading_screen.dart';
import 'package:plantai/screens/login_screen.dart';
import 'package:plantai/screens/verify_email_screen.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.userChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingScreen(message: 'Cargando...');
        }

        final user = snapshot.data;
        if (user == null) return const SignInScreen();

        final usesPassword =
        user.providerData.any((p) => p.providerId == 'password');
        if (usesPassword && !user.emailVerified) {
          return const VerifyEmailScreen();
        }

        return const HomeScreen();
      },
    );
  }
}