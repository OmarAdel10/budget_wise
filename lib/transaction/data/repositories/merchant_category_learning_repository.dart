import 'package:budget_wise/transaction/data/models/merchant_category_mapping.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MerchantCategoryLearningRepository {
  static const _prefsKey = 'merchant_category_mappings';

  final SharedPreferences prefs;
  final String ledgerOwnerId;

  MerchantCategoryLearningRepository({
    required this.prefs,
    required this.ledgerOwnerId,
  });

  List<MerchantCategoryMapping> loadLocalMappings() {
    final rawMappings = prefs.getStringList(_prefsKey) ?? [];
    return rawMappings.map(MerchantCategoryMapping.fromJson).toList()
      ..sort((a, b) => b.useCount.compareTo(a.useCount));
  }

  Future<void> saveLocalMappings(List<MerchantCategoryMapping> mappings) async {
    await prefs.setStringList(
      _prefsKey,
      mappings.map((mapping) => mapping.toJson()).toList(),
    );
  }

  MerchantCategoryMapping? findBestMapping({
    required String merchantName,
    required TransactionType transactionType,
    List<MerchantCategoryMapping>? mappings,
  }) {
    final candidates =
        (mappings ?? loadLocalMappings())
            .where((mapping) => mapping.transactionType == transactionType)
            .where((mapping) => mapping.matchesMerchant(merchantName))
            .toList()
          ..sort((a, b) => b.useCount.compareTo(a.useCount));

    return candidates.firstOrNull;
  }

  Future<MerchantCategoryMapping> saveMapping({
    required String merchantName,
    required String categoryId,
    required String categoryTitle,
    required TransactionType transactionType,
  }) async {
    final mappings = loadLocalMappings();
    final existingIndex = mappings.indexWhere(
      (mapping) =>
          mapping.transactionType == transactionType &&
          mapping.matchesMerchant(merchantName),
    );

    final MerchantCategoryMapping saved;
    if (existingIndex == -1) {
      saved = MerchantCategoryMapping.create(
        merchantName: merchantName,
        categoryId: categoryId,
        categoryTitle: categoryTitle,
        transactionType: transactionType,
        userId: ledgerOwnerId,
      );
      mappings.add(saved);
    } else {
      saved = mappings[existingIndex].incrementUse(
        categoryId: categoryId,
        categoryTitle: categoryTitle,
        transactionType: transactionType,
        userId: ledgerOwnerId,
      );
      mappings[existingIndex] = saved;
    }

    await saveLocalMappings(mappings);
    return saved;
  }

  Future<void> deleteMapping(String id) async {
    final mappings = loadLocalMappings();
    final index = mappings.indexWhere((item) => item.id == id);
    if (index == -1) return;

    mappings.removeAt(index);
    await saveLocalMappings(mappings);
  }
}
