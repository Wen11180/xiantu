import 'package:flutter/foundation.dart';

enum TimeOfDayMode {
  dawn,
  day,
  dusk,
  night,
}

extension TimeOfDayModeX on TimeOfDayMode {
  String get label {
    switch (this) {
      case TimeOfDayMode.dawn:
        return '晨曦';
      case TimeOfDayMode.day:
        return '白昼';
      case TimeOfDayMode.dusk:
        return '暮色';
      case TimeOfDayMode.night:
        return '夜色';
    }
  }
}

enum WeatherMode {
  clear,
  rain,
  snow,
}

extension WeatherModeX on WeatherMode {
  String get label {
    switch (this) {
      case WeatherMode.clear:
        return '晴朗';
      case WeatherMode.rain:
        return '细雨';
      case WeatherMode.snow:
        return '飞雪';
    }
  }
}

@immutable
class AppSettings {
  const AppSettings({
    this.timeOfDay = TimeOfDayMode.dawn,
    this.weather = WeatherMode.clear,
    this.reducedMotion = false,
    this.lowPowerMode = false,
    this.audioMuted = true,
    this.devDraftPreviewEnabled = false,
    this.showDevAssetLabels = false,
  });

  final TimeOfDayMode timeOfDay;
  final WeatherMode weather;
  final bool reducedMotion;
  final bool lowPowerMode;
  final bool audioMuted;

  /// Debug/Profile-only flag allowing `draft` assets to preview with a clear
  /// unapproved watermark. Always ignored in release builds.
  final bool devDraftPreviewEnabled;

  /// Debug-only flag to overlay technical asset IDs/paths on placeholder slots.
  /// Defaults to false so main pages remain clean and art-first.
  final bool showDevAssetLabels;

  bool get effectiveDevDraftPreview => !kReleaseMode && devDraftPreviewEnabled;

  AppSettings copyWith({
    TimeOfDayMode? timeOfDay,
    WeatherMode? weather,
    bool? reducedMotion,
    bool? lowPowerMode,
    bool? audioMuted,
    bool? devDraftPreviewEnabled,
    bool? showDevAssetLabels,
  }) {
    return AppSettings(
      timeOfDay: timeOfDay ?? this.timeOfDay,
      weather: weather ?? this.weather,
      reducedMotion: reducedMotion ?? this.reducedMotion,
      lowPowerMode: lowPowerMode ?? this.lowPowerMode,
      audioMuted: audioMuted ?? this.audioMuted,
      devDraftPreviewEnabled:
          devDraftPreviewEnabled ?? this.devDraftPreviewEnabled,
      showDevAssetLabels: showDevAssetLabels ?? this.showDevAssetLabels,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'timeOfDay': timeOfDay.name,
      'weather': weather.name,
      'reducedMotion': reducedMotion,
      'lowPowerMode': lowPowerMode,
      'audioMuted': audioMuted,
      'devDraftPreviewEnabled': devDraftPreviewEnabled,
      'showDevAssetLabels': showDevAssetLabels,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      timeOfDay: TimeOfDayMode.values.firstWhere(
        (TimeOfDayMode e) => e.name == json['timeOfDay'],
        orElse: () => TimeOfDayMode.dawn,
      ),
      weather: WeatherMode.values.firstWhere(
        (WeatherMode e) => e.name == json['weather'],
        orElse: () => WeatherMode.clear,
      ),
      reducedMotion: (json['reducedMotion'] as bool?) ?? false,
      lowPowerMode: (json['lowPowerMode'] as bool?) ?? false,
      audioMuted: (json['audioMuted'] as bool?) ?? true,
      devDraftPreviewEnabled:
          !kReleaseMode && ((json['devDraftPreviewEnabled'] as bool?) ?? false),
      showDevAssetLabels:
          !kReleaseMode && ((json['showDevAssetLabels'] as bool?) ?? false),
    );
  }
}
