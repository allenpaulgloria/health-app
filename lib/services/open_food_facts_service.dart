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
            'User-Agent': 'VitalLog-Android/1.0 (https://github.com/allenpaulgloria/health-app)',
          },
        )
        .timeout(const Duration(seconds: 12));

    if (response.statusCode != 200) return null;
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    if ((json['status'] as num?)?.toInt() != 1) return null;

    final product = json['product'] as Map<String, dynamic>?;
    if (product == null) return null;

    final name = (product['product_name'] as String?)?.trim();
    if (name == null || name.isEmpty) return null;

    final brand = (product['brands'] as String?)?.split(',').first.trim() ?? '';
    final nutriments =
        (product['nutriments'] as Map<String, dynamic>?) ?? const {};

    double? readNum(String key) {
      final raw = nutriments[key];
      if (raw is num) return raw.toDouble();
      if (raw is String) return double.tryParse(raw);
      return null;
    }

    final hasServing = readNum('energy-kcal_serving') != null;
    final calories = hasServing
        ? (readNum('energy-kcal_serving') ?? 0)
        : (readNum('energy-kcal_100g') ?? 0);
    final protein = hasServing
        ? (readNum('proteins_serving') ?? 0)
        : (readNum('proteins_100g') ?? 0);
    final carbs = hasServing
        ? (readNum('carbohydrates_serving') ?? 0)
        : (readNum('carbohydrates_100g') ?? 0);
    final fat = hasServing
        ? (readNum('fat_serving') ?? 0)
        : (readNum('fat_100g') ?? 0);

    final servingLabel = hasServing
        ? ((product['serving_size'] as String?)?.trim().isNotEmpty == true
            ? (product['serving_size'] as String).trim()
            : '1 serving')
        : '100 g';

    return FoodItem(
      name: name,
      brand: brand,
      barcode: cleaned,
      servingSize: 100,
      servingUnit: servingLabel,
      calories: double.parse(calories.toStringAsFixed(1)),
      protein: double.parse(protein.toStringAsFixed(1)),
      carbs: double.parse(carbs.toStringAsFixed(1)),
      fat: double.parse(fat.toStringAsFixed(1)),
      source: 'openfoodfacts',
    );
  }
}
