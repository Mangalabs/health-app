/// O relatório de clima como o servidor manda. Campo ausente fica nulo: a tela
/// mostra "sem dado" em vez de completar por conta própria.
library;

enum Sky { clear, partlyCloudy, cloudy, fog }

enum RainLevel {
  none('Sem chuva'),
  light('Chuva fraca'),
  moderate('Chuva moderada'),
  heavy('Chuva forte');

  const RainLevel(this.label);
  final String label;
}

Sky _sky(Object? value) => switch (value) {
  'clear' => Sky.clear,
  'partly_cloudy' => Sky.partlyCloudy,
  'fog' => Sky.fog,
  _ => Sky.cloudy,
};

RainLevel _rain(Object? value) =>
    RainLevel.values.asNameMap()[value] ?? RainLevel.none;

double? _num(Object? value) => value is num ? value.toDouble() : null;

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

String _text(Object? value) => value is String ? value : '';

List<Map<String, dynamic>> _maps(Object? value) => value is List
    ? [
        for (final item in value)
          if (item is Map) Map<String, dynamic>.from(item),
      ]
    : const [];

/// Município usado nas consultas. É o que fica guardado no celular.
class WeatherPlace {
  const WeatherPlace({
    required this.ibge,
    required this.name,
    required this.uf,
    required this.lat,
    required this.lon,
    this.fromGps = false,
    this.approximate = false,
    this.locatedAt,
  });

  final String ibge;
  final String name;
  final String uf;

  /// Arredondadas (cerca de 1 km).
  final double lat;
  final double lon;
  final bool fromGps;

  /// Coordenadas do centro do território, não da cidade.
  final bool approximate;

  /// Quando a localização foi lida do aparelho.
  final DateTime? locatedAt;

  String get title => '$name/$uf';

  factory WeatherPlace.fromJson(Map<String, dynamic> json) => WeatherPlace(
    ibge: _text(json['ibge']),
    name: _text(json['name']),
    uf: _text(json['uf']),
    lat: _num(json['lat']) ?? 0,
    lon: _num(json['lon']) ?? 0,
    fromGps: json['source'] == 'gps',
    approximate: json['approximate'] == true,
    locatedAt: _date(json['locatedAt']),
  );

  Map<String, dynamic> toJson() => {
    'ibge': ibge,
    'name': name,
    'uf': uf,
    'lat': lat,
    'lon': lon,
    'source': fromGps ? 'gps' : 'manual',
    'approximate': approximate,
    if (locatedAt != null) 'locatedAt': locatedAt!.toIso8601String(),
  };

  /// Corpo de `POST /weather/report`.
  Map<String, dynamic> toQuery() => {
    'ibge': ibge,
    'lat': lat,
    'lon': lon,
    'source': fromGps ? 'gps' : 'manual',
  };

  WeatherPlace copyWith({bool? approximate, DateTime? locatedAt}) =>
      WeatherPlace(
        ibge: ibge,
        name: name,
        uf: uf,
        lat: lat,
        lon: lon,
        fromGps: fromGps,
        approximate: approximate ?? this.approximate,
        locatedAt: locatedAt ?? this.locatedAt,
      );
}

class City {
  const City({required this.ibge, required this.name, required this.uf});

  final String ibge;
  final String name;
  final String uf;

  factory City.fromJson(Map<String, dynamic> json) => City(
    ibge: _text(json['ibge']),
    name: _text(json['name']),
    uf: _text(json['uf']),
  );
}

class CurrentWeather {
  const CurrentWeather({
    required this.observedAt,
    required this.label,
    this.sky = Sky.clear,
    this.rain = RainLevel.none,
    this.thunder = false,
    this.storm = false,
    this.temperature,
    this.apparentTemperature,
    this.humidity,
    this.windSpeed,
    this.windDirection,
    this.windGusts,
    this.uvIndex,
    this.hot = false,
    this.cold = false,
    this.dryAir = false,
    this.windy = false,
  });

  final DateTime observedAt;
  final String label;
  final Sky sky;
  final RainLevel rain;
  final bool thunder;
  final bool storm;
  final double? temperature;
  final double? apparentTemperature;
  final double? humidity;
  final double? windSpeed;
  final double? windDirection;
  final double? windGusts;
  final double? uvIndex;
  final bool hot;
  final bool cold;
  final bool dryAir;
  final bool windy;

  static CurrentWeather? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final observedAt = _date(raw['observedAt']);
    if (observedAt == null) return null;
    return CurrentWeather(
      observedAt: observedAt,
      label: _text(raw['label']),
      sky: _sky(raw['sky']),
      rain: _rain(raw['rain']),
      thunder: raw['thunder'] == true,
      storm: raw['storm'] == true,
      temperature: _num(raw['temperature']),
      apparentTemperature: _num(raw['apparentTemperature']),
      humidity: _num(raw['humidity']),
      windSpeed: _num(raw['windSpeed']),
      windDirection: _num(raw['windDirection']),
      windGusts: _num(raw['windGusts']),
      uvIndex: _num(raw['uvIndex']),
      hot: raw['hot'] == true,
      cold: raw['cold'] == true,
      dryAir: raw['dryAir'] == true,
      windy: raw['windy'] == true,
    );
  }
}

class HourWeather {
  const HourWeather({
    required this.time,
    required this.label,
    required this.sky,
    required this.rain,
    required this.thunder,
    this.temperature,
    this.precipitationProbability,
  });

  final DateTime time;
  final String label;
  final Sky sky;
  final RainLevel rain;
  final bool thunder;
  final double? temperature;
  final double? precipitationProbability;

  static HourWeather? tryParse(Map<String, dynamic> raw) {
    final time = _date(raw['time']);
    if (time == null) return null;
    return HourWeather(
      time: time,
      label: _text(raw['label']),
      sky: _sky(raw['sky']),
      rain: _rain(raw['rain']),
      thunder: raw['thunder'] == true,
      temperature: _num(raw['temperature']),
      precipitationProbability: _num(raw['precipitationProbability']),
    );
  }
}

class DayWeather {
  const DayWeather({
    required this.date,
    required this.label,
    required this.sky,
    required this.rain,
    required this.thunder,
    this.min,
    this.max,
    this.precipitationProbability,
    this.sunrise,
    this.sunset,
  });

  /// AAAA-MM-DD no lugar.
  final String date;
  final String label;
  final Sky sky;
  final RainLevel rain;
  final bool thunder;
  final double? min;
  final double? max;
  final double? precipitationProbability;
  final DateTime? sunrise;
  final DateTime? sunset;

  factory DayWeather.fromJson(Map<String, dynamic> raw) => DayWeather(
    date: _text(raw['date']),
    label: _text(raw['label']),
    sky: _sky(raw['sky']),
    rain: _rain(raw['rain']),
    thunder: raw['thunder'] == true,
    min: _num(raw['min']),
    max: _num(raw['max']),
    precipitationProbability: _num(raw['precipitationProbability']),
    sunrise: _date(raw['sunrise']),
    sunset: _date(raw['sunset']),
  );
}

class OfficialPeriod {
  const OfficialPeriod({required this.period, required this.summary});

  final String period;
  final String summary;

  String get label => switch (period) {
    'manha' => 'manhã',
    'tarde' => 'tarde',
    'noite' => 'noite',
    _ => 'o dia',
  };
}

/// Previsão do INMET para um dia.
class OfficialDay {
  const OfficialDay({required this.date, required this.periods});

  final String date;
  final List<OfficialPeriod> periods;

  factory OfficialDay.fromJson(Map<String, dynamic> raw) => OfficialDay(
    date: _text(raw['date']),
    periods: [
      for (final p in _maps(raw['periods']))
        OfficialPeriod(
          period: _text(p['period']),
          summary: _text(p['summary']),
        ),
    ],
  );
}

class OfficialAlert {
  const OfficialAlert({
    required this.id,
    required this.source,
    required this.kind,
    required this.issuer,
    required this.event,
    required this.severity,
    required this.emphasis,
    required this.description,
    required this.url,
    required this.checkedAt,
    this.issuedAt,
    this.startsAt,
    this.endsAt,
    this.instructions = const [],
    this.area = '',
    this.match = 'municipality',
  });

  final String id;

  /// INMET, DEFESA_CIVIL ou CEMADEN.
  final String source;
  final String kind;
  final String issuer;
  final String event;

  /// Nível com o nome que a fonte usa.
  final String severity;

  /// 1 discreto, 2 médio, 3 forte. Só para o destaque na tela.
  final int emphasis;
  final DateTime? issuedAt;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final String description;
  final List<String> instructions;
  final String area;

  /// municipality, point ou partial.
  final String match;
  final String url;
  final DateTime checkedAt;

  String get kindLabel => switch (kind) {
    'meteorological_warning' => 'Aviso meteorológico',
    'civil_defense_alert' => 'Alerta da Defesa Civil',
    _ => 'Monitoramento de risco',
  };

  /// Já vale, ou começa até [moment]. O INMET publica avisos de dias à frente.
  bool startsBy(DateTime moment) =>
      startsAt == null || !startsAt!.isAfter(moment);

  /// Sem data de término, vale por 6 h desde a última consulta.
  bool activeAt(DateTime now) => endsAt != null
      ? endsAt!.isAfter(now)
      : now.difference(checkedAt) < const Duration(hours: 6);

  static OfficialAlert? tryParse(Map<String, dynamic> raw) {
    final id = _text(raw['id']);
    final checkedAt = _date(raw['checkedAt']);
    if (id.isEmpty || checkedAt == null) return null;
    return OfficialAlert(
      id: id,
      source: _text(raw['source']),
      kind: _text(raw['kind']),
      issuer: _text(raw['issuer']),
      event: _text(raw['event']),
      severity: _text(raw['severity']),
      emphasis: (raw['emphasis'] is num ? (raw['emphasis'] as num).toInt() : 2)
          .clamp(1, 3),
      issuedAt: _date(raw['issuedAt']),
      startsAt: _date(raw['startsAt']),
      endsAt: _date(raw['endsAt']),
      description: _text(raw['description']),
      instructions: [
        if (raw['instructions'] is List)
          for (final line in raw['instructions'] as List)
            if (line is String) line,
      ],
      area: _text(raw['area']),
      match: _text(raw['match']),
      url: _text(raw['url']),
      checkedAt: checkedAt,
    );
  }
}

/// "Atenção" calculada da previsão. Não é oficial.
class Advisory {
  const Advisory({required this.kind, required this.title, required this.detail});

  final String kind;
  final String title;
  final String detail;
}

class SourceStatus {
  const SourceStatus({
    required this.id,
    required this.name,
    required this.url,
    required this.ok,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String url;
  final bool ok;
  final DateTime? updatedAt;

  /// A fonte cujos avisos ficam com este identificador.
  String? get alertSource => switch (id) {
    'inmet_alerts' => 'INMET',
    'idap' => 'DEFESA_CIVIL',
    'cemaden' => 'CEMADEN',
    _ => null,
  };
}

class WeatherReport {
  const WeatherReport({
    required this.place,
    required this.generatedAt,
    this.utcOffsetSeconds,
    this.current,
    this.hourly = const [],
    this.daily = const [],
    this.official = const [],
    this.alerts = const [],
    this.advisories = const [],
    this.sources = const [],
    this.raw = const {},
  });

  final WeatherPlace place;
  final DateTime generatedAt;

  /// Fuso do lugar; nulo quando a previsão não veio (usa o do aparelho).
  final int? utcOffsetSeconds;
  final CurrentWeather? current;
  final List<HourWeather> hourly;
  final List<DayWeather> daily;
  final List<OfficialDay> official;
  final List<OfficialAlert> alerts;
  final List<Advisory> advisories;
  final List<SourceStatus> sources;

  /// O que veio do servidor, para guardar no celular.
  final Map<String, dynamic> raw;

  /// Horário no relógio do lugar, para mostrar e para comparar datas.
  DateTime local(DateTime time) => utcOffsetSeconds == null
      ? time.toLocal()
      : time.toUtc().add(Duration(seconds: utcOffsetSeconds!));

  static const staleAfter = Duration(hours: 1);

  /// As condições de agora, só se ainda puderem ser chamadas de "agora".
  CurrentWeather? currentAt(DateTime now) {
    final value = current;
    if (value == null) return null;
    return now.difference(value.observedAt).abs() <= staleAfter ? value : null;
  }

  List<OfficialAlert> alertsAt(DateTime now) => [
    for (final alert in alerts)
      if (alert.activeAt(now)) alert,
  ];

  /// Quando uma fonte de avisos falha, os que ela já tinha mandado e ainda
  /// valem continuam no relatório novo.
  static Map<String, dynamic> keepingAlerts(
    Map<String, dynamic> next,
    WeatherReport? previous,
    DateTime now,
  ) {
    if (previous == null) return next;
    final report = WeatherReport.fromJson(next);
    if (report.place.ibge != previous.place.ibge) return next;
    final failed = {
      for (final source in report.sources)
        if (!source.ok) ?source.alertSource,
    };
    final present = {for (final alert in report.alerts) alert.id};
    final keep = {
      for (final alert in previous.alertsAt(now))
        if (failed.contains(alert.source) && !present.contains(alert.id))
          alert.id,
    };
    if (keep.isEmpty) return next;
    return {
      ...next,
      'alerts': [
        ..._maps(next['alerts']),
        for (final item in _maps(previous.raw['alerts']))
          if (keep.contains(item['id'])) item,
      ],
    };
  }

  factory WeatherReport.fromJson(Map<String, dynamic> json) => WeatherReport(
    place: WeatherPlace.fromJson(
      Map<String, dynamic>.from(json['place'] as Map),
    ),
    generatedAt: _date(json['generatedAt']) ?? DateTime.now(),
    utcOffsetSeconds: json['timezone'] == null
        ? null
        : (json['utcOffsetSeconds'] as num?)?.toInt(),
    current: CurrentWeather.tryParse(json['current']),
    hourly: [for (final h in _maps(json['hourly'])) ?HourWeather.tryParse(h)],
    daily: [for (final d in _maps(json['daily'])) DayWeather.fromJson(d)],
    official: [
      for (final d in _maps(json['official'])) OfficialDay.fromJson(d),
    ],
    alerts: [for (final a in _maps(json['alerts'])) ?OfficialAlert.tryParse(a)],
    advisories: [
      for (final a in _maps(json['advisories']))
        Advisory(
          kind: _text(a['kind']),
          title: _text(a['title']),
          detail: _text(a['detail']),
        ),
    ],
    sources: [
      for (final s in _maps(json['sources']))
        SourceStatus(
          id: _text(s['id']),
          name: _text(s['name']),
          url: _text(s['url']),
          ok: s['ok'] == true,
          updatedAt: _date(s['updatedAt']),
        ),
    ],
    raw: json,
  );
}
