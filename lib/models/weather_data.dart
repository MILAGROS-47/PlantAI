class WeatherData {
  final double temperature;
  final String condition;
  final int humidity;
  final double windSpeedKmh;
  final int rainProbability;
  final bool isRainySeason;

  final String? iconBaseUri;

  final String conditionType;

  WeatherData({
    required this.temperature,
    required this.condition,
    required this.humidity,
    required this.windSpeedKmh,
    required this.rainProbability,
    required this.isRainySeason,
    this.iconBaseUri,
    this.conditionType = '',
  });

  String? get iconUrl => iconBaseUri == null ? null : '$iconBaseUri.png';

  factory WeatherData.fromJson(Map<String, dynamic> json) {
    return WeatherData(
      temperature: (json['temperature']?['degrees'] as num?)?.toDouble() ?? 0.0,
      condition: json['weatherCondition']?['description']?['text'] ?? 'Sin datos',
      humidity: json['relativeHumidity'] ?? 0,
      windSpeedKmh: (json['wind']?['speed']?['value'] as num?)?.toDouble() ?? 0.0,
      rainProbability: json['precipitation']?['probability']?['percent'] ?? 0,
      isRainySeason: _calculateRainySeason(),
      iconBaseUri: json['weatherCondition']?['iconBaseUri'] as String?,
      conditionType: (json['weatherCondition']?['type'] ?? '').toString(),
    );
  }

  static bool _calculateRainySeason() {
    final month = DateTime.now().month;
    return month >= 10 || month <= 4;
  }
}

class PronosticoDia {
  final DateTime fecha;
  final double tempMax;
  final double tempMin;
  final int lluvia;
  final int humedad;
  final String condicion;

  const PronosticoDia({
    required this.fecha,
    required this.tempMax,
    required this.tempMin,
    required this.lluvia,
    required this.humedad,
    required this.condicion,
  });

  static const int lluviaRiesgo = 60;
  static const int humedadRiesgo = 85;
  static const double heladaRiesgo = 3;

  bool get riesgoRancha => lluvia >= lluviaRiesgo || humedad >= humedadRiesgo;

  bool get riesgoTizonTemprano => !riesgoRancha && tempMax >= 24 && humedad >= 70;

  bool get riesgoHelada => tempMin <= heladaRiesgo;

  bool get hayRiesgo => riesgoRancha || riesgoTizonTemprano || riesgoHelada;

  static int _porcentaje(dynamic v) => (v as num?)?.round() ?? 0;

  static PronosticoDia? desdeJson(Map<String, dynamic> j) {
    final f = j['displayDate'];
    if (f is! Map) return null;
    final anio = (f['year'] as num?)?.toInt();
    final mes = (f['month'] as num?)?.toInt();
    final dia = (f['day'] as num?)?.toInt();
    if (anio == null || mes == null || dia == null) return null;

    final d = j['daytimeForecast'];
    final n = j['nighttimeForecast'];
    int mayor(int a, int b) => a > b ? a : b;
    final lluviaDia = d is Map ? _porcentaje(d['precipitation']?['probability']?['percent']) : 0;
    final lluviaNoche = n is Map ? _porcentaje(n['precipitation']?['probability']?['percent']) : 0;
    final humDia = d is Map ? _porcentaje(d['relativeHumidity']) : 0;
    final humNoche = n is Map ? _porcentaje(n['relativeHumidity']) : 0;

    return PronosticoDia(
      fecha: DateTime(anio, mes, dia),
      tempMax: (j['maxTemperature']?['degrees'] as num?)?.toDouble() ?? 0,
      tempMin: (j['minTemperature']?['degrees'] as num?)?.toDouble() ?? 0,
      lluvia: mayor(lluviaDia, lluviaNoche),
      humedad: mayor(humDia, humNoche),
      condicion: d is Map ? (d['weatherCondition']?['description']?['text'] ?? '').toString() : '',
    );
  }
}
