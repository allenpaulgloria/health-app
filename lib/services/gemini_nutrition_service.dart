import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class EstimatedFoodItem {
  final String name;
  final String servingUnit;
  final double calories;
  final double protein;
  final double carbs;
  final double fat;

  const EstimatedFoodItem({
    required this.name,
    required this.servingUnit,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
  });

  EstimatedFoodItem copyWith({
    String? name,
    String? servingUnit,
    double? calories,
    double? protein,
    double? carbs,
    double? fat,
  }) {
    return EstimatedFoodItem(
      name: name ?? this.name,
      servingUnit: servingUnit ?? this.servingUnit,
      calories: calories ?? this.calories,
      protein: protein ?? this.protein,
      carbs: carbs ?? this.carbs,
      fat: fat ?? this.fat,
    );
  }

  /// Combines multiple ingredient/item estimates into a single recipe entry.
  static EstimatedFoodItem combine(
    List<EstimatedFoodItem> items, {
    String? customName,
    String? customServingUnit,
  }) {
    if (items.isEmpty) {
      return EstimatedFoodItem(
        name: (customName?.trim().isNotEmpty ?? false)
            ? customName!.trim()
            : 'Meal',
        servingUnit: (customServingUnit?.trim().isNotEmpty ?? false)
            ? customServingUnit!.trim()
            : '1 serving',
        calories: 0,
        protein: 0,
        carbs: 0,
        fat: 0,
      );
    }
    if (items.length == 1) {
      final only = items.first;
      return only.copyWith(
        name: (customName?.trim().isNotEmpty ?? false)
            ? customName!.trim()
            : only.name,
        servingUnit: (customServingUnit?.trim().isNotEmpty ?? false)
            ? customServingUnit!.trim()
            : only.servingUnit,
      );
    }
    double cal = 0, p = 0, c = 0, f = 0;
    for (final it in items) {
      cal += it.calories;
      p += it.protein;
      c += it.carbs;
      f += it.fat;
    }
    final fallbackName = items.take(3).map((e) => e.name).join(' + ');
    return EstimatedFoodItem(
      name: (customName?.trim().isNotEmpty ?? false)
          ? customName!.trim()
          : fallbackName,
      servingUnit: (customServingUnit?.trim().isNotEmpty ?? false)
          ? customServingUnit!.trim()
          : '1 serving',
      calories: double.parse(cal.toStringAsFixed(1)),
      protein: double.parse(p.toStringAsFixed(1)),
      carbs: double.parse(c.toStringAsFixed(1)),
      fat: double.parse(f.toStringAsFixed(1)),
    );
  }
}

/// Calls the modern Gemini Interactions REST API (v1) to estimate macros from
/// natural meal text, meal photos, or Nutrition Facts label photos.
class GeminiNutritionService {
  static const String _apiKeyStorageKey = 'vitallog_gemini_api_key';
  static const String defaultModel = 'gemini-helium';
  static const List<String> supportedModels = [
    'gemini-helium',
    'gemini-3.5-flash-lite',
    'gemini-4-neon',
  ];

  final FlutterSecureStorage _secureStorage;
  final http.Client _client;

  GeminiNutritionService({
    FlutterSecureStorage? secureStorage,
    http.Client? client,
  })  : _secureStorage = secureStorage ?? const FlutterSecureStorage(),
        _client = client ?? http.Client();

  Future<String?> getApiKey() async {
    final saved = await _secureStorage.read(key: _apiKeyStorageKey);
    if (saved != null && saved.trim().isNotEmpty) return saved.trim();
    const compileTimeKey = String.fromEnvironment('GEMINI_API_KEY');
    if (compileTimeKey.isNotEmpty) return compileTimeKey;
    return null;
  }

  Future<void> saveApiKey(String key) async {
    final trimmed = key.trim();
    if (trimmed.isEmpty) {
      await _secureStorage.delete(key: _apiKeyStorageKey);
    } else {
      await _secureStorage.write(key: _apiKeyStorageKey, value: trimmed);
    }
  }

  Future<List<EstimatedFoodItem>> estimateFromText({
    required String description,
    String model = defaultModel,
  }) async {
    final apiKey = await getApiKey();
    if (apiKey == null) {
      throw StateError(
        'No Gemini API key configured. Add your key in Settings -> AI Nutrition Assistant.',
      );
    }

    final prompt = '''
Estimate realistic calories and core macros (protein, carbs, fat in grams) for this food/dish:
"$description"

Rules:
- Treat a dish or recipe (for example "Chicken and Pork Adobo", "Sinigang na Baboy", or "Tuna Sandwich") as ONE single combined entry with its total calories and macros. Do NOT split a single dish into its individual cooking ingredients (oil, soy sauce, garlic, chicken, pork, etc.).
- Only return multiple entries if the user explicitly lists separate side items (for example "1 cup rice and 1 serving chicken adobo").
- Return strictly valid JSON matching the schema.
''';

    return _callInteractionsApi(
      apiKey: apiKey,
      model: model,
      input: prompt,
    );
  }

  Future<List<EstimatedFoodItem>> estimateFromImage({
    required Uint8List imageBytes,
    required String mimeType,
    String? userHint,
    bool isNutritionLabel = false,
    String model = defaultModel,
  }) async {
    final apiKey = await getApiKey();
    if (apiKey == null) {
      throw StateError(
        'No Gemini API key configured. Add your key in Settings -> AI Nutrition Assistant.',
      );
    }

    final instruction = isNutritionLabel
        ? 'Read this Nutrition Facts label carefully. Extract the exact product name (if visible, else "Packaged Food"), serving size description, calories, protein (g), carbs (g), and fat (g) for ONE serving as a single item.'
        : 'Identify the dish or meal in this photo and estimate realistic total calories, protein (g), carbs (g), and fat (g). Prefer returning a single combined dish entry (e.g. "Chicken and Pork Adobo") rather than listing raw cooking ingredients separately.';

    final hintLine =
        (userHint != null && userHint.trim().isNotEmpty) ? '\nAdditional context: $userHint' : '';

    final inputParts = [
      {'type': 'text', 'text': '$instruction$hintLine\nReturn strictly valid JSON matching the schema.'},
      {
        'type': 'image',
        'data': base64Encode(imageBytes),
        'mime_type': mimeType,
      },
    ];

    return _callInteractionsApi(
      apiKey: apiKey,
      model: model,
      input: inputParts,
    );
  }

  Future<List<EstimatedFoodItem>> _callInteractionsApi({
    required String apiKey,
    required String model,
    required Object input,
  }) async {
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1/interactions',
    );
    final body = {
      'model': model,
      'store': false,
      'system_instruction':
          'You are a precise nutritionist assistant. Always return realistic calories (kcal) and protein, carbs, and fat in grams for each food item. Round to 1 decimal place.',
      'input': input,
      'response_format': {
        'type': 'text',
        'mime_type': 'application/json',
        'schema': {
          'type': 'object',
          'properties': {
            'items': {
              'type': 'array',
              'items': {
                'type': 'object',
                'properties': {
                  'name': {'type': 'string'},
                  'serving_unit': {'type': 'string'},
                  'calories': {'type': 'number'},
                  'protein': {'type': 'number'},
                  'carbs': {'type': 'number'},
                  'fat': {'type': 'number'},
                },
                'required': [
                  'name',
                  'serving_unit',
                  'calories',
                  'protein',
                  'carbs',
                  'fat',
                ],
              },
            },
          },
          'required': ['items'],
        },
      },
    };

    final response = await _client
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'x-goog-api-key': apiKey,
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 35));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Gemini API error (${response.statusCode}): ${_extractErrorMessage(response.body)}',
      );
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final rawText = extractResponseText(decoded);
    if (rawText == null || rawText.trim().isEmpty) {
      throw Exception('Gemini returned an empty response.');
    }

    return parseEstimatedItemsJson(rawText);
  }

  static String? extractResponseText(Map<String, dynamic> decoded) {
    // 1. Modern Interactions v1 `steps` schema
    final steps = decoded['steps'];
    if (steps is List) {
      for (final step in steps.reversed) {
        if (step is! Map) continue;
        if (step['type'] == 'model_output' || step['role'] == 'model') {
          final content = step['content'] ?? step['parts'];
          if (content is String && content.trim().isNotEmpty) return content;
          if (content is List) {
            final buf = StringBuffer();
            for (final part in content) {
              if (part is Map && part['text'] is String) {
                buf.write(part['text']);
              }
            }
            if (buf.isNotEmpty) return buf.toString();
          }
        }
        if (step['text'] is String && (step['text'] as String).trim().isNotEmpty) {
          return step['text'] as String;
        }
      }
    }

    // 2. Fallback `outputs` array
    final outputs = decoded['outputs'];
    if (outputs is List) {
      for (final out in outputs.reversed) {
        if (out is Map && out['text'] is String) {
          return out['text'] as String;
        }
      }
    }

    // 3. Direct `output_text`
    if (decoded['output_text'] is String) {
      return decoded['output_text'] as String;
    }
    return null;
  }

  static List<EstimatedFoodItem> parseEstimatedItemsJson(String rawText) {
    var cleaned = rawText.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned
          .replaceFirst(RegExp(r'^```[a-zA-Z]*\s*'), '')
          .replaceFirst(RegExp(r'\s*```$'), '')
          .trim();
    }
    final parsed = jsonDecode(cleaned) as Map<String, dynamic>;
    final list = parsed['items'];
    if (list is! List) return const [];

    return list.whereType<Map>().map((item) {
      return EstimatedFoodItem(
        name: (item['name'] as String?)?.trim().isNotEmpty == true
            ? (item['name'] as String).trim()
            : 'Food item',
        servingUnit: (item['serving_unit'] as String?)?.trim().isNotEmpty == true
            ? (item['serving_unit'] as String).trim()
            : '1 serving',
        calories: ((item['calories'] as num?)?.toDouble() ?? 0).clamp(0, 10000),
        protein: ((item['protein'] as num?)?.toDouble() ?? 0).clamp(0, 1000),
        carbs: ((item['carbs'] as num?)?.toDouble() ?? 0).clamp(0, 1000),
        fat: ((item['fat'] as num?)?.toDouble() ?? 0).clamp(0, 1000),
      );
    }).toList();
  }

  String _extractErrorMessage(String body) {
    try {
      final map = jsonDecode(body);
      if (map is Map && map['error'] is Map && map['error']['message'] is String) {
        return map['error']['message'] as String;
      }
    } catch (_) {}
    return body.length > 160 ? body.substring(0, 160) : body;
  }
}
