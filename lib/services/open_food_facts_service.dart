import 'dart:convert';
import 'package:http/http.dart' as http;
import '../data/models/models.dart';

/// Free, zero-key barcode lookup powered by Open Food Facts.
class OpenFoodFactsService {
  final http.Client _client;

  OpenFoodFactsService({http.Client? client})
      : _client = client ?? http.Client();

  Future<FoodItem?> fetchByBarcode(String barcode) async {
    final cleaned = barcode.trim();
    if (cleaned.isEmpty) return null;

    final uri = Uri.parse(
      'https://world.openfoodfacts.org/api/v2/product/$cleaned.json',
    );
    final response = await _client
        .get(
          uri,
          headers: const {
            'User-Agent':
                'BigBoy-Android/1.5 (https://github.com/allenpaulgloria/health-app)',
          },
        )
        .timeout(const Duration(seconds: 12));

    if (response.statusCode != 200) return null;
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    return parseProductJson(cleaned, json);
  }

  /// Parses an Open Food Facts v2 product JSON payload, handling per-serving,
  /// serving-quantity scaling, per-100g, `_value`, and kJ->kcal fallbacks.
  static FoodItem? parseProductJson(String barcode, Map<String, dynamic> json) {
    if ((json['status'] as num?)?.toInt() != 1) return null;

    final product = json['product'] as Map<String, dynamic>?;
    if (product == null) return null;

    final name = _firstNonEmpty([
      product['product_name'],
      product['product_name_en'],
      product['generic_name'],
      product['generic_name_en'],
    ]);
    if (name == null) return null;

    final brand = (product['brands'] as String?)?.split(',').first.trim() ?? '';
    final rawNutriments = product['nutriments'];
    final nutriments = rawNutriments is Map
        ? Map<String, dynamic>.from(rawNutriments)
        : const <String, dynamic>{};

    double? readNum(String key) {
      final raw = nutriments[key];
      if (raw is num) return raw.toDouble();
      if (raw is String) return double.tryParse(raw.trim());
      return null;
    }

    final servingQty = _parseDouble(product['serving_quantity']);
    final hasAnyServing = readNum('energy-kcal_serving') != null ||
        readNum('energy-kj_serving') != null ||
        readNum('proteins_serving') != null ||
        readNum('carbohydrates_serving') != null ||
        readNum('fat_serving') != null;

    // Decide whether we report per-serving or per-100g consistently across all macros.
    final useServing = hasAnyServing || (servingQty != null && servingQty > 0);
    final scaleFrom100g =
        (servingQty != null && servingQty > 0) ? servingQty / 100.0 : null;

    double readMacro(String base) {
      if (useServing) {
        final s = readNum('${base}_serving');
        if (s != null) return s;
        final per100 = readNum('${base}_100g');
        if (per100 != null && scaleFrom100g != null) {
          return per100 * scaleFrom100g;
        }
        if (per100 != null && !hasAnyServing) return per100;
      }
      return readNum('${base}_100g') ??
          readNum('${base}_serving') ??
          readNum('${base}_value') ??
          readNum(base) ??
          0;
    }

    double readCalories() {
      double? kcalFromSuffix(String suffix) {
        final kcal = readNum('energy-kcal$suffix');
        if (kcal != null) return kcal;
        final kj = readNum('energy-kj$suffix');
        if (kj != null) return kj / 4.184;
        final energy = readNum('energy$suffix');
        if (energy != null) {
          final unit = (nutriments['energy_unit'] as String?)?.toLowerCase();
          if (unit == 'kcal') return energy;
          // Open Food Facts `energy_100g` / `energy_serving` is in kJ by spec.
          return energy / 4.184;
        }
        return null;
      }

      if (useServing) {
        final s = kcalFromSuffix('_serving');
        if (s != null) return s;
        final per100 = kcalFromSuffix('_100g');
        if (per100 != null && scaleFrom100g != null) {
          return per100 * scaleFrom100g;
        }
      }
      return kcalFromSuffix('_100g') ??
          kcalFromSuffix('_serving') ??
          kcalFromSuffix('_value') ??
          kcalFromSuffix('') ??
          0;
    }

    final protein = readMacro('proteins').clamp(0.0, 1000.0);
    final carbs = readMacro('carbohydrates').clamp(0.0, 1000.0);
    final fat = readMacro('fat').clamp(0.0, 1000.0);
    var calories = readCalories().clamp(0.0, 10000.0);

    // If macros are present but energy field was omitted, estimate kcal from 4/4/9.
    if (calories == 0 && (protein > 0 || carbs > 0 || fat > 0)) {
      calories = (protein * 4) + (carbs * 4) + (fat * 9);
    }

    final servingSizeStr = (product['serving_size'] as String?)?.trim();
    final servingLabel = useServing
        ? ((servingSizeStr != null && servingSizeStr.isNotEmpty)
            ? servingSizeStr
            : (servingQty != null && servingQty > 0
                ? '${servingQty.toStringAsFixed(0)} g'
                : '1 serving'))
        : '100 g';

    return FoodItem(
      name: name,
      brand: brand,
      barcode: barcode,
      servingSize: servingQty ?? 100,
      servingUnit: servingLabel,
      calories: double.parse(calories.toStringAsFixed(1)),
      protein: double.parse(protein.toStringAsFixed(1)),
      carbs: double.parse(carbs.toStringAsFixed(1)),
      fat: double.parse(fat.toStringAsFixed(1)),
      source: 'openfoodfacts',
    );
  }

  static bool hasNutritionData(FoodItem item) {
    return item.calories > 0 ||
        item.protein > 0 ||
        item.carbs > 0 ||
        item.fat > 0;
  }

  static String? _firstNonEmpty(List<Object?> candidates) {
    for (final c in candidates) {
      if (c is String && c.trim().isNotEmpty) return c.trim();
    }
    return null;
  }

  static double? _parseDouble(Object? raw) {
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw.trim());
    return null;
  }
}
