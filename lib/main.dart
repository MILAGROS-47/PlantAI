import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/chat_screen.dart';
import 'screens/intro_screen.dart';
import 'screens/register_screen.dart';
import 'screens/setting_screen.dart';
import 'services/registro_actividad.dart';
import 'services/tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await dotenv.load(fileName: ".env");

    await Tema.cargar();

    await Firebase.initializeApp();

    await Supabase.initialize(
      url: dotenv.env['SUPABASE_URL']!,
      anonKey: dotenv.env['SUPABASE_ANON_KEY']!,
    );
  } catch (e, st) {
    debugPrint('Error al iniciar: $e\n$st');
    runApp(StartupErrorApp(error: e.toString()));
    return;
  }

  final anterior = FlutterError.onError;
  FlutterError.onError = (details) {
    RegistroActividad.error('Error de la app', details.exceptionAsString());
    anterior?.call(details);
  };
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    RegistroActividad.error('Error de la app', error);
    return false;
  };

  ErrorWidget.builder = (details) {
    debugPrint('PANTALLA: error al dibujar -> ${details.exceptionAsString()}');
    return Container(
      constraints: const BoxConstraints(maxHeight: 220),
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(12),
      ),
      child: SingleChildScrollView(
        child: Text(
          'Esta sección no se pudo mostrar.\n${details.exceptionAsString()}',
          textDirection: TextDirection.ltr,
          style: const TextStyle(color: Color(0xFF8D3B00), fontSize: 12),
        ),
      ),
    );
  };

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PlantAI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primaryColor: const Color(0xFF1BEF00),
        scaffoldBackgroundColor: const Color(0xFF071717),
        useMaterial3: true,
      ),
      builder: Tema.envolver,
      home: const IntroGate(),
      routes: {
        '/register': (context) => const SignUpScreen(),
        '/settings': (context) => const SettingsScreen(),
        '/asistente': (context) => const ChatScreen(),
      },
    );
  }
}

class StartupErrorApp extends StatelessWidget {
  final String error;
  const StartupErrorApp({super.key, required this.error});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: SingleChildScrollView(
                child: Text('No se pudo iniciar la app:\n\n$error'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}