import 'dart:convert';

class AppSettings {
  const AppSettings({
    this.languageCode = 'en',
    this.onboardingComplete = false,
    this.highContrast = false,
    this.speechRate = 0.5,
    this.speechPitch = 1,
    this.detectionConfidence = 0.35,
    this.nmsIou = 0.45,
    this.personSimilarity = 0.6,
    this.objectSimilarity = 0.6,
    this.warningDistanceCm = 60,
    this.criticalDistanceCm = 30,
    this.vibrationIntensity = 80,
    this.speechDebounceMs = 2500,
    this.processEveryNthFrame = 2,
    this.clearPathSpeech = false,
    this.activityLoggingEnabled = true,
    this.esp32CamUrl = 'http://192.168.4.1:81/stream',
    this.esp32FocalPixels = 500,
  });

  final String languageCode;
  final bool onboardingComplete;
  final bool highContrast;
  final double speechRate;
  final double speechPitch;
  final double detectionConfidence;
  final double nmsIou;
  final double personSimilarity;
  final double objectSimilarity;
  final int warningDistanceCm;
  final int criticalDistanceCm;
  final int vibrationIntensity;
  final int speechDebounceMs;
  final int processEveryNthFrame;
  final bool clearPathSpeech;
  final bool activityLoggingEnabled;
  final String esp32CamUrl;
  final int esp32FocalPixels;

  AppSettings copyWith({
    String? languageCode,
    bool? onboardingComplete,
    bool? highContrast,
    double? speechRate,
    double? speechPitch,
    double? detectionConfidence,
    double? nmsIou,
    double? personSimilarity,
    double? objectSimilarity,
    int? warningDistanceCm,
    int? criticalDistanceCm,
    int? vibrationIntensity,
    int? speechDebounceMs,
    int? processEveryNthFrame,
    bool? clearPathSpeech,
    bool? activityLoggingEnabled,
    String? esp32CamUrl,
    int? esp32FocalPixels,
  }) => AppSettings(
    languageCode: languageCode ?? this.languageCode,
    onboardingComplete: onboardingComplete ?? this.onboardingComplete,
    highContrast: highContrast ?? this.highContrast,
    speechRate: speechRate ?? this.speechRate,
    speechPitch: speechPitch ?? this.speechPitch,
    detectionConfidence: detectionConfidence ?? this.detectionConfidence,
    nmsIou: nmsIou ?? this.nmsIou,
    personSimilarity: personSimilarity ?? this.personSimilarity,
    objectSimilarity: objectSimilarity ?? this.objectSimilarity,
    warningDistanceCm: warningDistanceCm ?? this.warningDistanceCm,
    criticalDistanceCm: criticalDistanceCm ?? this.criticalDistanceCm,
    vibrationIntensity: vibrationIntensity ?? this.vibrationIntensity,
    speechDebounceMs: speechDebounceMs ?? this.speechDebounceMs,
    processEveryNthFrame: processEveryNthFrame ?? this.processEveryNthFrame,
    clearPathSpeech: clearPathSpeech ?? this.clearPathSpeech,
    activityLoggingEnabled:
        activityLoggingEnabled ?? this.activityLoggingEnabled,
    esp32CamUrl: esp32CamUrl ?? this.esp32CamUrl,
    esp32FocalPixels: esp32FocalPixels ?? this.esp32FocalPixels,
  );

  Map<String, Object> toJson() => {
    'languageCode': languageCode,
    'onboardingComplete': onboardingComplete,
    'highContrast': highContrast,
    'speechRate': speechRate,
    'speechPitch': speechPitch,
    'detectionConfidence': detectionConfidence,
    'nmsIou': nmsIou,
    'personSimilarity': personSimilarity,
    'objectSimilarity': objectSimilarity,
    'warningDistanceCm': warningDistanceCm,
    'criticalDistanceCm': criticalDistanceCm,
    'vibrationIntensity': vibrationIntensity,
    'speechDebounceMs': speechDebounceMs,
    'processEveryNthFrame': processEveryNthFrame,
    'clearPathSpeech': clearPathSpeech,
    'activityLoggingEnabled': activityLoggingEnabled,
    'esp32CamUrl': esp32CamUrl,
    'esp32FocalPixels': esp32FocalPixels,
  };

  String encode() => jsonEncode(toJson());

  static AppSettings decode(String value) {
    final json = jsonDecode(value);
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Settings must be a JSON object.');
    }
    final defaults = const AppSettings();
    return defaults.copyWith(
      languageCode: json['languageCode'] as String? ?? defaults.languageCode,
      onboardingComplete:
          json['onboardingComplete'] as bool? ?? defaults.onboardingComplete,
      highContrast: json['highContrast'] as bool? ?? defaults.highContrast,
      speechRate:
          (json['speechRate'] as num?)?.toDouble() ?? defaults.speechRate,
      speechPitch:
          (json['speechPitch'] as num?)?.toDouble() ?? defaults.speechPitch,
      detectionConfidence:
          (json['detectionConfidence'] as num?)?.toDouble() ??
          defaults.detectionConfidence,
      nmsIou: (json['nmsIou'] as num?)?.toDouble() ?? defaults.nmsIou,
      personSimilarity:
          (json['personSimilarity'] as num?)?.toDouble() ??
          defaults.personSimilarity,
      objectSimilarity:
          (json['objectSimilarity'] as num?)?.toDouble() ??
          defaults.objectSimilarity,
      warningDistanceCm:
          json['warningDistanceCm'] as int? ?? defaults.warningDistanceCm,
      criticalDistanceCm:
          json['criticalDistanceCm'] as int? ?? defaults.criticalDistanceCm,
      vibrationIntensity:
          json['vibrationIntensity'] as int? ?? defaults.vibrationIntensity,
      speechDebounceMs:
          json['speechDebounceMs'] as int? ?? defaults.speechDebounceMs,
      processEveryNthFrame:
          json['processEveryNthFrame'] as int? ?? defaults.processEveryNthFrame,
      clearPathSpeech:
          json['clearPathSpeech'] as bool? ?? defaults.clearPathSpeech,
      activityLoggingEnabled:
          json['activityLoggingEnabled'] as bool? ??
          defaults.activityLoggingEnabled,
      esp32CamUrl: json['esp32CamUrl'] as String? ?? defaults.esp32CamUrl,
      esp32FocalPixels:
          json['esp32FocalPixels'] as int? ?? defaults.esp32FocalPixels,
    );
  }
}
