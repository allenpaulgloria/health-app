import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import '../../providers/app_providers.dart';
import '../../services/gemini_nutrition_service.dart';
import '../../services/open_food_facts_service.dart';
import '../settings/settings_screen.dart';
import 'barcode_scanner_screen.dart';

class AddFoodScreen extends ConsumerStatefulWidget {
  final DateTime date;
  final MealType initialMealType;
  final int initialTab;

  const AddFoodScreen({
    super.key,
    required this.date,
    required this.initialMealType,
    this.initialTab = 0,
  });

  @override
  ConsumerState<AddFoodScreen> createState() => _AddFoodScreenState();
}

class _AddFoodScreenState extends ConsumerState<AddFoodScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  late MealType _mealType;

  // Offline Search state
  final _searchCtrl = TextEditingController();
  List<FoodItem> _searchResults = const [];
  bool _loadingSearch = true;

  // AI Estimator state
  final _aiPromptCtrl = TextEditingController();
  final _aiRecipeNameCtrl = TextEditingController();
  final _aiRecipeServingCtrl = TextEditingController(text: '1 serving');
  bool _aiLoading = false;
  String? _aiError;
  bool _saveAiToLibrary = true;
  bool _combineAiAsSingleRecipe = true;
  List<EstimatedFoodItem> _aiEstimates = const [];

  // Barcode state
  final _barcodeCtrl = TextEditingController();
  bool _barcodeLoading = false;
  String? _barcodeError;
  FoodItem? _barcodeMatch;
  String? _pendingCustomBarcode;
  String? _pendingAiBarcode;

  // Custom Food state
  final _customNameCtrl = TextEditingController();
  final _customBrandCtrl = TextEditingController();
  final _customServingCtrl = TextEditingController(text: '1 serving');
  final _customCalCtrl = TextEditingController();
  final _customProteinCtrl = TextEditingController();
  final _customCarbsCtrl = TextEditingController();
  final _customFatCtrl = TextEditingController();
  bool _saveCustomToLibrary = true;

  @override
  void initState() {
    super.initState();
    _mealType = widget.initialMealType;
    _tabCtrl = TabController(
      length: 4,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 3),
    );
    _tabCtrl.addListener(_onTabChanged);
    _runSearch('');
  }

  void _onTabChanged() {
    if (_tabCtrl.index == 1 && !_tabCtrl.indexIsChanging) {
      final searchQuery = _searchCtrl.text.trim();
      if (searchQuery.isNotEmpty && _aiPromptCtrl.text.trim().isEmpty) {
        _aiPromptCtrl.text = searchQuery;
      }
    }
  }

  @override
  void dispose() {
    _tabCtrl.removeListener(_onTabChanged);
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    _aiPromptCtrl.dispose();
    _aiRecipeNameCtrl.dispose();
    _aiRecipeServingCtrl.dispose();
    _barcodeCtrl.dispose();
    _customNameCtrl.dispose();
    _customBrandCtrl.dispose();
    _customServingCtrl.dispose();
    _customCalCtrl.dispose();
    _customProteinCtrl.dispose();
    _customCarbsCtrl.dispose();
    _customFatCtrl.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String query) async {
    setState(() => _loadingSearch = true);
    final db = ref.read(databaseProvider);
    await db.ensureSeededFoods();
    final items = await db.searchFoods(query);
    if (!mounted) return;
    setState(() {
      _searchResults = items;
      _loadingSearch = false;
    });
  }

  /// Switches straight from Library search to the AI tab without retyping
  /// and starts estimating immediately.
  void _handoffSearchToAi(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    FocusScope.of(context).unfocus();
    _aiPromptCtrl.text = trimmed;
    _tabCtrl.animateTo(1);
    _estimateAiText();
  }

  String _smartRecipeTitle(List<EstimatedFoodItem> items, String promptText) {
    if (items.length == 1) return items.first.name;
    final cleanPrompt = promptText.trim();
    if (cleanPrompt.isNotEmpty && cleanPrompt.length <= 60) {
      // Title-case first letter nicely if all lowercase
      if (cleanPrompt == cleanPrompt.toLowerCase()) {
        return cleanPrompt
            .split(RegExp(r'\s+'))
            .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
            .join(' ');
      }
      return cleanPrompt;
    }
    return EstimatedFoodItem.combine(items).name;
  }

  void _populateAiResults(List<EstimatedFoodItem> items, String promptText) {
    _aiEstimates = items;
    _combineAiAsSingleRecipe = true;
    if (items.isNotEmpty) {
      _aiRecipeNameCtrl.text = _smartRecipeTitle(items, promptText);
      _aiRecipeServingCtrl.text =
          items.length == 1 ? items.first.servingUnit : '1 serving';
    }
  }

  Future<void> _confirmAndLogFoodItem(FoodItem item) async {
    final servingsCtrl = TextEditingController(text: '1');
    double mult = 1.0;

    final confirmed = await showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: Theme.of(ctx)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  '${item.servingUnit}${item.brand.isNotEmpty ? ' • ${item.brand}' : ''}',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  children: [0.5, 1.0, 1.5, 2.0].map((preset) {
                    return ChoiceChip(
                      label: Text('${preset}x'),
                      selected: (mult - preset).abs() < 0.01,
                      onSelected: (_) {
                        setModalState(() {
                          mult = preset;
                          servingsCtrl.text = preset.toString();
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: servingsCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Number of Servings',
                  ),
                  onChanged: (v) {
                    final parsed = double.tryParse(v.trim());
                    if (parsed != null && parsed > 0) {
                      setModalState(() => mult = parsed);
                    }
                  },
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${(item.calories * mult).round()} kcal   •   '
                    'P ${(item.protein * mult).toStringAsFixed(1)}g   '
                    'C ${(item.carbs * mult).toStringAsFixed(1)}g   '
                    'F ${(item.fat * mult).toStringAsFixed(1)}g',
                    textAlign: TextAlign.center,
                    style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx, mult),
                    child: Text('Add to ${_mealType.label}'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    if (confirmed == null || !mounted) return;
    await ref.read(foodLogsProvider.notifier).addLog(
          FoodLog(
            date: VitalFormatters.dateKey(widget.date),
            mealType: _mealType,
            foodId: item.id,
            foodName: item.name,
            servingUnit: item.servingUnit,
            servings: confirmed,
            calories: item.calories * confirmed,
            protein: item.protein * confirmed,
            carbs: item.carbs * confirmed,
            fat: item.fat * confirmed,
            loggedAt: DateTime.now(),
          ),
        );
    if (mounted) Navigator.pop(context, true);
  }

  // ---- AI Estimator Actions ----
  Future<void> _estimateAiText() async {
    final text = _aiPromptCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _aiLoading = true;
      _aiError = null;
      _aiEstimates = const [];
    });
    try {
      final settings =
          ref.read(settingsProvider).valueOrNull ?? const AppSettings();
      final items = await ref.read(geminiNutritionProvider).estimateFromText(
            description: text,
            model: settings.geminiModel,
          );
      if (!mounted) return;
      setState(() {
        _populateAiResults(items, text);
        _aiLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _aiError = e.toString().replaceFirst('Bad state: ', '');
        _aiLoading = false;
      });
    }
  }

  Future<void> _estimateAiImage({
    required ImageSource source,
    required bool isLabel,
  }) async {
    final picker = ImagePicker();
    final xfile = await picker.pickImage(
      source: source,
      maxWidth: 1280,
      imageQuality: 85,
    );
    if (xfile == null || !mounted) return;
    final Uint8List bytes = await xfile.readAsBytes();
    final mime = xfile.name.toLowerCase().endsWith('.png')
        ? 'image/png'
        : 'image/jpeg';

    setState(() {
      _aiLoading = true;
      _aiError = null;
      _aiEstimates = const [];
    });
    try {
      final settings =
          ref.read(settingsProvider).valueOrNull ?? const AppSettings();
      final hint = _aiPromptCtrl.text.trim();
      final items = await ref.read(geminiNutritionProvider).estimateFromImage(
            imageBytes: bytes,
            mimeType: mime,
            userHint: hint,
            isNutritionLabel: isLabel,
            model: settings.geminiModel,
          );
      if (!mounted) return;
      setState(() {
        _populateAiResults(items, hint);
        _aiLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _aiError = e.toString().replaceFirst('Bad state: ', '');
        _aiLoading = false;
      });
    }
  }

  Future<void> _logAiEstimates() async {
    if (_aiEstimates.isEmpty) return;
    final db = ref.read(databaseProvider);
    final dateStr = VitalFormatters.dateKey(widget.date);
    final now = DateTime.now();

    final List<EstimatedFoodItem> itemsToSave = _combineAiAsSingleRecipe
        ? [
            EstimatedFoodItem.combine(
              _aiEstimates,
              customName: _aiRecipeNameCtrl.text.trim(),
              customServingUnit: _aiRecipeServingCtrl.text.trim(),
            ),
          ]
        : _aiEstimates;

    final logs = <FoodLog>[];
    for (final est in itemsToSave) {
      int? savedId;
      if (_saveAiToLibrary) {
        savedId = await db.saveAiFoodOffline(
          FoodItem(
            name: est.name,
            brand: 'AI Saved',
            barcode: itemsToSave.length == 1 ? _pendingAiBarcode : null,
            servingUnit: est.servingUnit,
            calories: est.calories,
            protein: est.protein,
            carbs: est.carbs,
            fat: est.fat,
            source: 'ai',
            lastUsedAt: now,
          ),
          maxAiFoods: 100,
        );
      }
      logs.add(
        FoodLog(
          date: dateStr,
          mealType: _mealType,
          foodId: savedId,
          foodName: est.name,
          servingUnit: est.servingUnit,
          servings: 1.0,
          calories: est.calories,
          protein: est.protein,
          carbs: est.carbs,
          fat: est.fat,
          loggedAt: now,
        ),
      );
    }

    await ref.read(foodLogsProvider.notifier).addMultipleLogs(logs);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _editAiItem(int index) async {
    final item = _aiEstimates[index];
    final nameCtrl = TextEditingController(text: item.name);
    final unitCtrl = TextEditingController(text: item.servingUnit);
    final calCtrl = TextEditingController(text: item.calories.toStringAsFixed(0));
    final pCtrl = TextEditingController(text: item.protein.toStringAsFixed(1));
    final cCtrl = TextEditingController(text: item.carbs.toStringAsFixed(1));
    final fCtrl = TextEditingController(text: item.fat.toStringAsFixed(1));

    final updated = await showDialog<EstimatedFoodItem>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Adjust Estimate'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Food Name'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: unitCtrl,
                decoration: const InputDecoration(labelText: 'Portion'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: calCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Calories (kcal)'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: pCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'P (g)'),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      controller: cCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'C (g)'),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      controller: fCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'F (g)'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(
                ctx,
                item.copyWith(
                  name: nameCtrl.text.trim(),
                  servingUnit: unitCtrl.text.trim(),
                  calories: double.tryParse(calCtrl.text.trim()) ?? item.calories,
                  protein: double.tryParse(pCtrl.text.trim()) ?? item.protein,
                  carbs: double.tryParse(cCtrl.text.trim()) ?? item.carbs,
                  fat: double.tryParse(fCtrl.text.trim()) ?? item.fat,
                ),
              );
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (updated != null && mounted) {
      setState(() {
        final copy = [..._aiEstimates];
        copy[index] = updated;
        _aiEstimates = copy;
        if (copy.length == 1) {
          _aiRecipeNameCtrl.text = updated.name;
          _aiRecipeServingCtrl.text = updated.servingUnit;
        }
      });
    }
  }

  // ---- Barcode Actions ----
  Future<void> _lookupBarcode(String rawCode) async {
    final code = rawCode.trim();
    if (code.isEmpty) return;
    _barcodeCtrl.text = code;
    setState(() {
      _barcodeLoading = true;
      _barcodeError = null;
      _barcodeMatch = null;
    });

    final db = ref.read(databaseProvider);
    final cached = await db.findFoodByBarcode(code);
    if (cached != null && OpenFoodFactsService.hasNutritionData(cached)) {
      if (!mounted) return;
      setState(() {
        _barcodeMatch = cached;
        _barcodeLoading = false;
      });
      return;
    }

    try {
      final fetched = await ref.read(openFoodFactsProvider).fetchByBarcode(code);
      if (!mounted) return;
      if (fetched == null) {
        setState(() {
          _barcodeError =
              'Barcode "$code" was not found in Open Food Facts. You can snap its Nutrition Label in the AI tab or add it as a Custom Food.';
          _barcodeLoading = false;
        });
        return;
      }
      if (OpenFoodFactsService.hasNutritionData(fetched)) {
        final savedId = await db.upsertFood(
          cached?.id != null ? fetched.copyWith(id: cached!.id) : fetched,
        );
        final saved = fetched.copyWith(id: savedId);
        setState(() {
          _barcodeMatch = saved;
          _barcodeLoading = false;
        });
        _runSearch(_searchCtrl.text);
      } else {
        // Product name found, but Open Food Facts has no nutrition data yet.
        // Do not cache an empty 0-macro stub; let user snap label, estimate with AI, or enter macros.
        setState(() {
          _barcodeMatch = fetched;
          _barcodeLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _barcodeError =
            'Could not reach Open Food Facts (offline or network issue). Cached barcodes still work offline.';
        _barcodeLoading = false;
      });
    }
  }

  Future<void> _scanBarcodeWithCamera() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const BarcodeScannerScreen()),
    );
    if (code != null && code.isNotEmpty) {
      await _lookupBarcode(code);
    }
  }

  // ---- Custom Food Action ----
  Future<void> _saveAndLogCustomFood() async {
    final name = _customNameCtrl.text.trim();
    final cals = double.tryParse(_customCalCtrl.text.trim());
    if (name.isEmpty || cals == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter at least a food name and calories.')),
      );
      return;
    }
    final protein = double.tryParse(_customProteinCtrl.text.trim()) ?? 0;
    final carbs = double.tryParse(_customCarbsCtrl.text.trim()) ?? 0;
    final fat = double.tryParse(_customFatCtrl.text.trim()) ?? 0;
    final serving = _customServingCtrl.text.trim().isEmpty
        ? '1 serving'
        : _customServingCtrl.text.trim();

    int? foodId;
    if (_saveCustomToLibrary) {
      foodId = await ref.read(databaseProvider).upsertFood(
            FoodItem(
              name: name,
              brand: _customBrandCtrl.text.trim(),
              barcode: _pendingCustomBarcode,
              servingUnit: serving,
              calories: cals,
              protein: protein,
              carbs: carbs,
              fat: fat,
              source: 'custom',
              lastUsedAt: DateTime.now(),
            ),
          );
    }

    await ref.read(foodLogsProvider.notifier).addLog(
          FoodLog(
            date: VitalFormatters.dateKey(widget.date),
            mealType: _mealType,
            foodId: foodId,
            foodName: name,
            servingUnit: serving,
            servings: 1.0,
            calories: cals,
            protein: protein,
            carbs: carbs,
            fat: fat,
            loggedAt: DateTime.now(),
          ),
        );
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final combinedEstimate = _aiEstimates.isNotEmpty
        ? EstimatedFoodItem.combine(
            _aiEstimates,
            customName: _aiRecipeNameCtrl.text.trim(),
            customServingUnit: _aiRecipeServingCtrl.text.trim(),
          )
        : null;
    final query = _searchCtrl.text.trim();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Add Food'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<MealType>(
                value: _mealType,
                items: MealType.values
                    .map((m) => DropdownMenuItem(value: m, child: Text(m.label)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _mealType = v);
                },
              ),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: const [
            Tab(icon: Icon(Icons.search_rounded, size: 18), text: 'Library'),
            Tab(icon: Icon(Icons.auto_awesome_rounded, size: 18), text: 'AI'),
            Tab(icon: Icon(Icons.qr_code_scanner_rounded, size: 18), text: 'Scan'),
            Tab(icon: Icon(Icons.edit_note_rounded, size: 18), text: 'Custom'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: [
          // ---- Tab 1: Offline Search & Library ----
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: TextField(
                  controller: _searchCtrl,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search offline foods (e.g. rice, adobo, egg)...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded),
                            onPressed: () {
                              _searchCtrl.clear();
                              _runSearch('');
                            },
                          )
                        : null,
                  ),
                  onChanged: _runSearch,
                  onSubmitted: (val) {
                    if (_searchResults.isEmpty && val.trim().isNotEmpty) {
                      _handoffSearchToAi(val);
                    }
                  },
                ),
              ),
              Expanded(
                child: _loadingSearch
                    ? const Center(child: CircularProgressIndicator())
                    : _searchResults.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 40,
                                    color: scheme.primary,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    query.isNotEmpty
                                        ? 'No offline match for "$query"'
                                        : 'No offline foods yet.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Estimate it with AI as 1 entry and keep it saved offline for next time (up to 100 AI foods).',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  if (query.isNotEmpty) ...[
                                    const SizedBox(height: 16),
                                    FilledButton.icon(
                                      onPressed: () => _handoffSearchToAi(query),
                                      icon: const Icon(
                                        Icons.auto_awesome_rounded,
                                        size: 18,
                                      ),
                                      label: Text('Estimate "$query" with AI'),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: _searchResults.length +
                                (query.isNotEmpty ? 1 : 0),
                            separatorBuilder: (_, _) => const Divider(height: 1),
                            itemBuilder: (_, idx) {
                              if (idx == _searchResults.length) {
                                return ListTile(
                                  leading: Icon(
                                    Icons.auto_awesome_rounded,
                                    color: scheme.primary,
                                  ),
                                  title: Text(
                                    'Estimate "$query" with AI',
                                    style: TextStyle(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: const Text(
                                    'Not the exact dish? Estimate & save offline',
                                  ),
                                  onTap: () => _handoffSearchToAi(query),
                                );
                              }
                              final item = _searchResults[idx];
                              return ListTile(
                                onTap: () => _confirmAndLogFoodItem(item),
                                title: Text(
                                  item.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  '${item.servingUnit} • '
                                  'P ${item.protein.round()}g  C ${item.carbs.round()}g  F ${item.fat.round()}g',
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '${item.calories.round()} kcal',
                                      style: theme.textTheme.labelLarge?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: item.isFavorite
                                          ? 'Remove Favorite'
                                          : 'Favorite',
                                      icon: Icon(
                                        item.isFavorite
                                            ? Icons.star_rounded
                                            : Icons.star_border_rounded,
                                        color: item.isFavorite
                                            ? Colors.amber
                                            : scheme.onSurfaceVariant,
                                      ),
                                      onPressed: () async {
                                        if (item.id == null) return;
                                        await ref
                                            .read(databaseProvider)
                                            .toggleFavoriteFood(
                                              item.id!,
                                              !item.isFavorite,
                                            );
                                        _runSearch(_searchCtrl.text);
                                      },
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'Delete from library',
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 20,
                                      ),
                                      onPressed: () async {
                                        if (item.id == null) return;
                                        final ok = await showDialog<bool>(
                                          context: context,
                                          builder: (ctx) => AlertDialog(
                                            title: Text('Delete ${item.name}?'),
                                            content: const Text(
                                              'Removes this food from your offline library. Past meal logs will not be affected.',
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(ctx, false),
                                                child: const Text('Cancel'),
                                              ),
                                              FilledButton(
                                                style: FilledButton.styleFrom(
                                                  backgroundColor: Theme.of(ctx)
                                                      .colorScheme
                                                      .error,
                                                  foregroundColor: Theme.of(ctx)
                                                      .colorScheme
                                                      .onError,
                                                ),
                                                onPressed: () =>
                                                    Navigator.pop(ctx, true),
                                                child: const Text('Delete'),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (ok == true) {
                                          await ref
                                              .read(databaseProvider)
                                              .deleteFood(item.id!);
                                          _runSearch(_searchCtrl.text);
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),

          // ---- Tab 2: Gemini AI Estimator ----
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Describe your dish or snap a photo of your meal / Nutrition Facts label. Dishes log as 1 combined recipe entry and stay cached offline (up to 100 AI foods).',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _aiPromptCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Dish or meal description (or photo hint)',
                  hintText: 'e.g. Chicken and Pork Adobo (1 bowl)',
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _aiLoading ? null : _estimateAiText,
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: const Text('Estimate from Text'),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _aiLoading
                          ? null
                          : () => _estimateAiImage(
                                source: ImageSource.camera,
                                isLabel: false,
                              ),
                      icon: const Icon(Icons.camera_alt_outlined, size: 18),
                      label: const Text('Meal Photo'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _aiLoading
                          ? null
                          : () => _estimateAiImage(
                                source: ImageSource.camera,
                                isLabel: true,
                              ),
                      icon: const Icon(Icons.document_scanner_outlined, size: 18),
                      label: const Text('Label Photo'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  onPressed: _aiLoading
                      ? null
                      : () => _estimateAiImage(
                            source: ImageSource.gallery,
                            isLabel: false,
                          ),
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: const Text('Pick Photo from Gallery'),
                ),
              ),
              if (_aiLoading) ...[
                const SizedBox(height: 16),
                const Center(child: CircularProgressIndicator()),
              ],
              if (_aiError != null) ...[
                const SizedBox(height: 12),
                Card(
                  color: scheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _aiError!,
                          style: TextStyle(color: scheme.onErrorContainer),
                        ),
                        if (_aiError!.contains('API key')) ...[
                          const SizedBox(height: 8),
                          FilledButton.tonal(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const SettingsScreen(),
                                ),
                              );
                            },
                            child: const Text('Open Settings'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
              if (_aiEstimates.isNotEmpty && combinedEstimate != null) ...[
                const SizedBox(height: 16),
                if (_aiEstimates.length > 1)
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Combine as 1 recipe entry'),
                    subtitle: const Text(
                      'Logs & saves as one dish instead of separate ingredient lines',
                    ),
                    value: _combineAiAsSingleRecipe,
                    onChanged: (v) =>
                        setState(() => _combineAiAsSingleRecipe = v),
                  ),
                if (_combineAiAsSingleRecipe) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: _aiRecipeNameCtrl,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Recipe / Dish Name',
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _aiRecipeServingCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Serving Size',
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${combinedEstimate.calories.round()} kcal   •   '
                              'P ${combinedEstimate.protein.toStringAsFixed(1)}g   '
                              'C ${combinedEstimate.carbs.toStringAsFixed(1)}g   '
                              'F ${combinedEstimate.fat.toStringAsFixed(1)}g',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (_aiEstimates.length == 1) ...[
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: () => _editAiItem(0),
                                icon: const Icon(Icons.tune_rounded, size: 16),
                                label: const Text('Adjust Macros'),
                              ),
                            ),
                          ] else ...[
                            const SizedBox(height: 10),
                            Text(
                              'Breakdown (${_aiEstimates.length} parts — tap to tweak):',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            for (int i = 0; i < _aiEstimates.length; i++)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                onTap: () => _editAiItem(i),
                                title: Text(_aiEstimates[i].name),
                                subtitle: Text(
                                  '${_aiEstimates[i].calories.round()} kcal • '
                                  'P ${_aiEstimates[i].protein.round()}g '
                                  'C ${_aiEstimates[i].carbs.round()}g '
                                  'F ${_aiEstimates[i].fat.round()}g',
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.close_rounded, size: 18),
                                  onPressed: () {
                                    setState(() {
                                      final copy = [..._aiEstimates]..removeAt(i);
                                      _aiEstimates = copy;
                                    });
                                  },
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ] else ...[
                  Text(
                    'Review Separate Items (tap any item to adjust)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(
                      children: [
                        for (int i = 0; i < _aiEstimates.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          ListTile(
                            onTap: () => _editAiItem(i),
                            title: Text(
                              _aiEstimates[i].name,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              '${_aiEstimates[i].servingUnit} • '
                              'P ${_aiEstimates[i].protein.round()}g  '
                              'C ${_aiEstimates[i].carbs.round()}g  '
                              'F ${_aiEstimates[i].fat.round()}g',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${_aiEstimates[i].calories.round()} kcal',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.close_rounded, size: 18),
                                  onPressed: () {
                                    setState(() {
                                      final copy = [..._aiEstimates]..removeAt(i);
                                      _aiEstimates = copy;
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _saveAiToLibrary,
                  onChanged: (v) =>
                      setState(() => _saveAiToLibrary = v ?? true),
                  title: const Text('Save offline for future use (max 100 AI foods)'),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _logAiEstimates,
                    icon: const Icon(Icons.check_rounded),
                    label: Text(
                      _combineAiAsSingleRecipe
                          ? 'Log 1 Entry to ${_mealType.label}'
                          : 'Log ${_aiEstimates.length} Item(s) to ${_mealType.label}',
                    ),
                  ),
                ),
              ],
            ],
          ),

          // ---- Tab 3: Barcode Scan (Open Food Facts + Offline Cache) ----
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _barcodeLoading ? null : _scanBarcodeWithCamera,
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: const Text('Scan Barcode with Camera'),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _barcodeCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Or enter barcode manually',
                        hintText: 'e.g. 4800016644801',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.tonal(
                    onPressed: _barcodeLoading
                        ? null
                        : () => _lookupBarcode(_barcodeCtrl.text),
                    child: const Text('Lookup'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (_barcodeLoading)
                const Center(child: CircularProgressIndicator()),
              if (_barcodeError != null)
                Card(
                  color: scheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      _barcodeError!,
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                  ),
                ),
              if (_barcodeMatch != null)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _barcodeMatch!.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          [
                            if (_barcodeMatch!.brand.isNotEmpty)
                              _barcodeMatch!.brand,
                            _barcodeMatch!.servingUnit,
                          ].join(' • '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (OpenFoodFactsService.hasNutritionData(
                          _barcodeMatch!,
                        )) ...[
                          Text(
                            '${_barcodeMatch!.calories.round()} kcal • '
                            'P ${_barcodeMatch!.protein.toStringAsFixed(1)}g • '
                            'C ${_barcodeMatch!.carbs.toStringAsFixed(1)}g • '
                            'F ${_barcodeMatch!.fat.toStringAsFixed(1)}g',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: () =>
                                  _confirmAndLogFoodItem(_barcodeMatch!),
                              child: Text('Log to ${_mealType.label}'),
                            ),
                          ),
                        ] else ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: scheme.secondaryContainer
                                  .withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Product found in Open Food Facts, but nutrition facts have not been added by contributors yet. Snap the label, estimate with AI, or enter macros once to save it offline for this barcode.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () {
                                    final item = _barcodeMatch!;
                                    _pendingAiBarcode = item.barcode;
                                    _aiPromptCtrl.text = [
                                      if (item.brand.isNotEmpty) item.brand,
                                      item.name,
                                    ].join(' ');
                                    _tabCtrl.animateTo(1);
                                    _estimateAiImage(
                                      source: ImageSource.camera,
                                      isLabel: true,
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.document_scanner_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Snap Label'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.tonalIcon(
                                  onPressed: () {
                                    final item = _barcodeMatch!;
                                    _pendingAiBarcode = item.barcode;
                                    final desc = [
                                      if (item.brand.isNotEmpty) item.brand,
                                      item.name,
                                      '(${item.servingUnit})',
                                    ].join(' ');
                                    _handoffSearchToAi(desc);
                                  },
                                  icon: const Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('AI Estimate'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: () {
                                final item = _barcodeMatch!;
                                _customNameCtrl.text = item.name;
                                _customBrandCtrl.text = item.brand;
                                _customServingCtrl.text = item.servingUnit;
                                _pendingCustomBarcode = item.barcode;
                                _tabCtrl.animateTo(3);
                              },
                              icon: const Icon(Icons.edit_note_rounded, size: 18),
                              label: const Text('Enter Macros & Save Barcode'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),

          // ---- Tab 4: Custom Food / Quick Add ----
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _customNameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Food / Meal Name *',
                  hintText: 'e.g. Homemade Protein Shake',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customBrandCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Brand / Category',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _customServingCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Serving Size',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _customCalCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Calories (kcal) *',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customProteinCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Protein (g)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _customCarbsCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Carbs (g)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _customFatCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Fat (g)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _saveCustomToLibrary,
                onChanged: (v) =>
                    setState(() => _saveCustomToLibrary = v ?? true),
                title: const Text('Save to my offline food library'),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saveAndLogCustomFood,
                  child: Text('Add to ${_mealType.label}'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
