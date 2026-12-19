import 'dart:convert';

import 'package:flutter/services.dart';

class PhraseCatalog {
  const PhraseCatalog(this._events, this._classes);

  const PhraseCatalog.builtIn()
    : _events = const {
        'critical_obstacle': {
          'en': 'Critical obstacle nearby.',
          'ar': 'تحذير، عائق قريب جدًا.',
        },
        'obstacle_warning': {'en': 'Obstacle nearby.', 'ar': 'يوجد عائق قريب.'},
        'person_recognized': {
          'en': 'This is {name_en}.',
          'ar': 'هذا {name_ar}.',
        },
        'object_recognized': {
          'en': 'This is your {name_en}.',
          'ar': 'هذا {name_ar} الخاص بك.',
        },
        'class_detected': {'en': '{label} ahead.', 'ar': '{label_ar} أمامك.'},
      },
      _classes = const {
        'person': {'en': 'person', 'ar': 'شخص'},
        'chair': {'en': 'chair', 'ar': 'كرسي'},
        'bottle': {'en': 'bottle', 'ar': 'زجاجة'},
        'stairs': {'en': 'stairs', 'ar': 'سلالم'},
        'door': {'en': 'door', 'ar': 'باب'},
        'curb': {'en': 'curb', 'ar': 'رصيف'},
      };

  final Map<String, Map<String, String>> _events;
  final Map<String, Map<String, String>> _classes;

  static Future<PhraseCatalog> load() async {
    final text = await rootBundle.loadString(
      'assets/config/phrases_ar_en.json',
    );
    final decoded = jsonDecode(text);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Phrase catalog has an invalid schema.');
    }
    return fromMap(decoded);
  }

  static PhraseCatalog fromMap(Map<String, dynamic> decoded) {
    if (decoded['events'] is! Map<String, dynamic> ||
        decoded['classes'] is! Map<String, dynamic>) {
      throw const FormatException('Phrase catalog has an invalid schema.');
    }
    return PhraseCatalog(
      _readTranslations(decoded['events'] as Map<String, dynamic>),
      _readTranslations(decoded['classes'] as Map<String, dynamic>),
    );
  }

  String render(
    String event,
    String languageCode, {
    Map<String, String> values = const {},
  }) {
    final language = languageCode == 'ar' ? 'ar' : 'en';
    final template = _events[event]?[language] ?? _events[event]?['en'];
    if (template == null) {
      throw StateError('Phrase event is not configured: $event');
    }
    return template.replaceAllMapped(
      RegExp(r'\{([a-zA-Z0-9_]+)\}'),
      (match) => values[match.group(1)] ?? '',
    );
  }

  String className(String name, String languageCode) {
    final translations = _classes[name.toLowerCase()];
    if (translations == null) return name;
    return translations[languageCode == 'ar' ? 'ar' : 'en'] ?? name;
  }

  static Map<String, Map<String, String>> _readTranslations(
    Map<String, dynamic> source,
  ) {
    final result = <String, Map<String, String>>{};
    for (final entry in source.entries) {
      final value = entry.value;
      if (value is! Map<String, dynamic> ||
          value['en'] is! String ||
          value['ar'] is! String) {
        throw FormatException('Translation entry "${entry.key}" is invalid.');
      }
      result[entry.key] = {
        'en': value['en']! as String,
        'ar': value['ar']! as String,
      };
    }
    return result;
  }
}
