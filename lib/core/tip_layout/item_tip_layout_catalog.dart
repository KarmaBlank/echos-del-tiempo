import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'item_tip_layout.dart';

/// The only class that reads `assets/layouts/item_tip.tip.json`
/// (docs/specs/item_tip_blocks.md § 3). No file, or a bad one: the
/// standard layout.
class ItemTipLayoutCatalog extends ChangeNotifier {
  ItemTipLayoutCatalog({AssetBundle? bundle}) : _bundle = bundle;

  /// The game's.
  static ItemTipLayoutCatalog instance = ItemTipLayoutCatalog();

  static const path = 'assets/layouts/item_tip.tip.json';

  AssetBundle? _bundle;
  ItemTipLayout _layout = ItemTipLayout.standard;

  /// What was ignored while loading.
  final log = <String>[];

  ItemTipLayout get layout => _layout;

  Future<void> load({AssetBundle? bundle}) async {
    if (bundle != null) _bundle = bundle;
    _layout = ItemTipLayout.standard;
    try {
      final text =
          await (_bundle ?? rootBundle).loadString(path, cache: false);
      _layout = ItemTipLayout.parse(text);
    } on FlutterError {
      // No file: the standard layout.
    } on Object catch (e) {
      final m = 'ficha de arma ilegible: $e';
      log.add(m);
      debugPrint('[item-tip] $m');
    }
    notifyListeners();
  }

  /// Sets the layout in memory (editor, tests).
  void put(ItemTipLayout layout) {
    _layout = layout;
    notifyListeners();
  }
}
