import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import '../models/weather_data.dart';

class WeatherService {
  static const _huanucoLat = -9.9306;
  static const _huanucoLng = -76.2422;

  static WeatherData? ultimo;

  static double? _ultimaLat;
  static double? _ultimaLng;

  Future<Position?> getUserLocation() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return null;
    }
    if (permission == LocationPermission.deniedForever) return null;

    try {
      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
        timeLimit: const Duration(seconds: 8),
      );
    } catch (_) {
      return null;
    }
  }

  Future<WeatherData> getCurrentWeather() async {
    final apiKey = dotenv.env['GOOGLE_WEATHER_API_KEY'] ?? '';
    if (apiKey.isEmpty) {
      throw Exception('GOOGLE_WEATHER_API_KEY no configurada en .env');
    }

    final position = await getUserLocation();
    final lat = position?.latitude ?? _huanucoLat;
    final lng = position?.longitude ?? _huanucoLng;
    _ultimaLat = lat;
    _ultimaLng = lng;

    final url = Uri.parse(
      'https://weather.googleapis.com/v1/currentConditions:lookup'
          '?key=$apiKey&location.latitude=$lat&location.longitude=$lng&unitsSystem=METRIC&languageCode=es',
    );

    final response = await http.get(url);

    if (response.statusCode != 200) {
      throw Exception('Error ${response.statusCode}: ${response.body}');
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final clima = WeatherData.fromJson(json);
    ultimo = clima;
    return clima;
  }

  Future<List<PronosticoDia>> getPronostico({int dias = 5}) async {
    final apiKey = dotenv.env['GOOGLE_WEATHER_API_KEY'] ?? '';
    if (apiKey.isEmpty) {
      throw Exception('GOOGLE_WEATHER_API_KEY no configurada en .env');
    }

    var lat = _ultimaLat;
    var lng = _ultimaLng;
    if (lat == null || lng == null) {
      final position = await getUserLocation();
      lat = position?.latitude ?? _huanucoLat;
      lng = position?.longitude ?? _huanucoLng;
      _ultimaLat = lat;
      _ultimaLng = lng;
    }

    final url = Uri.parse(
      'https://weather.googleapis.com/v1/forecast/days:lookup'
      '?key=$apiKey&location.latitude=$lat&location.longitude=$lng'
      '&days=$dias&pageSize=$dias&unitsSystem=METRIC&languageCode=es',
    );

    final response = await http.get(url).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Error ${response.statusCode}: ${response.body}');
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final filas = (json['forecastDays'] as List?) ?? const [];
    final lista = <PronosticoDia>[];
    for (final f in filas) {
      if (f is Map) {
        final dia = PronosticoDia.desdeJson(Map<String, dynamic>.from(f));
        if (dia != null) lista.add(dia);
      }
    }
    return lista;
  }
}