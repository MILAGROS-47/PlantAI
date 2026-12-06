import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/weather_data.dart';
import 'registro_actividad.dart';
import 'weather_service.dart';

class NotificacionesService {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _iniciado = false;

  static const _claveActivas = 'notificaciones_activas';
  static const _claveUltimaVez = 'notificaciones_programadas_el';

  static const _canal = 'clima';
  static const _nombreCanal = 'Clima y riesgo de enfermedades';
  static const _descripcionCanal =
      'Resumen del clima de cada mañana y alertas de lluvia, humedad o helada.';

  static const _idResumen = 100;
  static const _idAlerta = 200;
  static const _idPrueba = 300;
  static const _diasProgramados = 5;

  static const _zona = 'America/Lima';

  static Future<bool> get activas async {
    final sp = await SharedPreferences.getInstance();
    return sp.getBool(_claveActivas) ?? true;
  }

  static Future<void> _iniciar() async {
    if (_iniciado) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _iniciado = true;
  }

  static Future<bool> pedirPermiso() async {
    try {
      await _iniciar();
      final android = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      final ok = await android?.requestNotificationsPermission();
      return ok ?? true;
    } catch (e) {
      debugPrint('NOTIFICACIONES: no se pudo pedir el permiso -> $e');
      return false;
    }
  }

  static NotificationDetails _detalles(String cuerpo) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _canal,
        _nombreCanal,
        channelDescription: _descripcionCanal,
        importance: Importance.high,
        priority: Priority.high,
        styleInformation: BigTextStyleInformation(cuerpo),
      ),
    );
  }

  static Future<bool> cambiar(bool activar) async {
    final sp = await SharedPreferences.getInstance();
    if (!activar) {
      await sp.setBool(_claveActivas, false);
      await cancelarTodas();
      return true;
    }
    final permitido = await pedirPermiso();
    if (!permitido) {
      await sp.setBool(_claveActivas, false);
      return false;
    }
    await sp.setBool(_claveActivas, true);
    try {
      const texto = 'Cada mañana recibirás el clima del día y te avisaremos '
          'cuando haya riesgo de rancha, tizón temprano o helada.';
      await _plugin.show(
        id: _idPrueba,
        title: 'Notificaciones de PlantAI activadas',
        body: texto,
        notificationDetails: _detalles(texto),
      );
    } catch (e) {
      debugPrint('NOTIFICACIONES: no se pudo mostrar el aviso de prueba -> $e');
    }
    await programar(forzar: true);
    return true;
  }

  static Future<void> cancelarTodas() async {
    try {
      await _iniciar();
      await _plugin.cancelAll();
      final sp = await SharedPreferences.getInstance();
      await sp.remove(_claveUltimaVez);
    } catch (e) {
      debugPrint('NOTIFICACIONES: no se pudieron cancelar -> $e');
    }
  }

  static Future<void> programar({bool forzar = false, bool pedirPermisoSiFalta = false}) async {
    try {
      final sp = await SharedPreferences.getInstance();
      if (!(sp.getBool(_claveActivas) ?? true)) return;

      final ultima = DateTime.tryParse(sp.getString(_claveUltimaVez) ?? '');
      if (!forzar && ultima != null && DateTime.now().difference(ultima) < const Duration(hours: 3)) {
        return;
      }

      await _iniciar();
      if (pedirPermisoSiFalta) {
        final permitido = await pedirPermiso();
        if (!permitido) {
          await sp.setBool(_claveActivas, false);
          return;
        }
      }

      final dias = await WeatherService().getPronostico(dias: _diasProgramados);
      if (dias.isEmpty) return;

      for (var i = 0; i < 10; i++) {
        await _plugin.cancel(id: _idResumen + i);
        await _plugin.cancel(id: _idAlerta + i);
      }

      final lima = tz.getLocation(_zona);
      final ahora = tz.TZDateTime.now(lima);
      var programadas = 0;

      for (var i = 0; i < dias.length && i < 10; i++) {
        final d = dias[i];

        final manana = tz.TZDateTime(lima, d.fecha.year, d.fecha.month, d.fecha.day, 6, 30);
        if (manana.isAfter(ahora)) {
          final cuerpo = _cuerpoResumen(d);
          await _plugin.zonedSchedule(
            id: _idResumen + i,
            title: _tituloResumen(d),
            body: cuerpo,
            scheduledDate: manana,
            notificationDetails: _detalles(cuerpo),
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          );
          programadas++;
        }

        if (d.hayRiesgo) {
          final vispera = tz.TZDateTime(lima, d.fecha.year, d.fecha.month, d.fecha.day, 17, 30)
              .subtract(const Duration(days: 1));
          if (vispera.isAfter(ahora)) {
            final cuerpo = _cuerpoAlerta(d);
            await _plugin.zonedSchedule(
              id: _idAlerta + i,
              title: _tituloAlerta(d),
              body: cuerpo,
              scheduledDate: vispera,
              notificationDetails: _detalles(cuerpo),
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            );
            programadas++;
          }
        }
      }

      await sp.setString(_claveUltimaVez, DateTime.now().toIso8601String());
      debugPrint('NOTIFICACIONES: $programadas avisos programados para ${dias.length} días');
      RegistroActividad.info('Notificaciones', '$programadas avisos para ${dias.length} días');
    } catch (e) {
      debugPrint('NOTIFICACIONES: no se pudieron programar -> $e');
      RegistroActividad.error('Notificaciones', e);
    }
  }

  static String _tituloResumen(PronosticoDia d) =>
      'Clima de hoy: ${d.tempMin.round()}° a ${d.tempMax.round()}°, lluvia ${d.lluvia} %';

  static String _cuerpoResumen(PronosticoDia d) {
    if (d.riesgoHelada) {
      return 'Puede helar (mínima de ${d.tempMin.round()}°). Protege tu cultivo y revisa las hojas al amanecer.';
    }
    if (d.riesgoRancha) {
      return 'Hoy el clima favorece la rancha (tizón tardío): lluvia ${d.lluvia} % y humedad ${d.humedad} %. '
          'Revisa las hojas de tu papa y, si vas a fumigar, hazlo antes de que llueva.';
    }
    if (d.riesgoTizonTemprano) {
      return 'Día templado y húmedo: favorece el tizón temprano. Revisa las hojas de abajo de tu papa.';
    }
    final condicion = d.condicion.isEmpty ? '' : '${_mayuscula(d.condicion)}. ';
    return '${condicion}Buen día para revisar tu chacra. Si ves manchas en las hojas, toma una foto con PlantAI.';
  }

  static String _tituloAlerta(PronosticoDia d) {
    if (d.riesgoHelada) return 'Mañana: riesgo de helada';
    if (d.riesgoRancha) return 'Mañana: clima favorable para la rancha';
    return 'Mañana: clima favorable para el tizón temprano';
  }

  static String _cuerpoAlerta(PronosticoDia d) {
    if (d.riesgoHelada) {
      return 'La temperatura puede bajar a ${d.tempMin.round()}°. Protege hoy tu cultivo.';
    }
    if (d.riesgoRancha) {
      return 'Se espera lluvia (${d.lluvia} %) y humedad alta (${d.humedad} %). '
          'Revisa tu papa hoy: la rancha avanza rápido con la lluvia.';
    }
    return 'Se espera un día templado (${d.tempMax.round()}°) y húmedo. '
        'Revisa las hojas de abajo, donde empieza el tizón temprano.';
  }

  static String _mayuscula(String t) => t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
}
