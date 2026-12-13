import 'dart:convert';

/// Blocks of the weapon tooltip (docs/specs/item_tip_blocks.md § 2).
enum TipBlockId {
  header,
  kind,
  stats,
  requirements,
  separator,
  implicit,
  mods,
  element,
  passive,
  skills,
  weight,
  origin,
  flavor;

  static TipBlockId? parse(String? s) =>
      values.where((v) => v.name == s).firstOrNull;
}

/// Where a block goes (item_tip_blocks.md § 3).
enum TipPlace {
  main,
  detail,
  hidden;

  static TipPlace parse(String? s) =>
      values.where((v) => v.name == s).firstOrNull ?? TipPlace.main;
}

/// When the requirements line shows.
enum TipWhen {
  always,
  unmet;

  static TipWhen parse(String? s) =>
      values.where((v) => v.name == s).firstOrNull ?? TipWhen.always;
}

/// One block of the tooltip and where it goes.
class TipBlock {
  const TipBlock(this.id,
      {this.place = TipPlace.main, this.when = TipWhen.always});

  final TipBlockId id;
  final TipPlace place;
  final TipWhen when;

  TipBlock copyWith({TipPlace? place, TipWhen? when}) =>
      TipBlock(id, place: place ?? this.place, when: when ?? this.when);

  Map<String, Object?> toJson() => {
        'id': id.name,
        'place': place.name,
        if (id == TipBlockId.requirements) 'when': when.name,
      };

  @override
  bool operator ==(Object other) =>
      other is TipBlock &&
      other.id == id &&
      other.place == place &&
      other.when == when;

  @override
  int get hashCode => Object.hash(id, place, when);
}

/// The weapon tooltip layout (`assets/layouts/item_tip.tip.json`): the
/// blocks in order. Every [TipBlockId] is present exactly once; one the
/// file leaves out is hidden.
class ItemTipLayout {
  ItemTipLayout(List<TipBlock> blocks) : blocks = List.unmodifiable(_complete(blocks));

  final List<TipBlock> blocks;

  /// Default layout (item_tip_blocks.md § 4).
  static final standard = ItemTipLayout(const [
    TipBlock(TipBlockId.header),
    TipBlock(TipBlockId.kind),
    TipBlock(TipBlockId.stats),
    TipBlock(TipBlockId.requirements, when: TipWhen.unmet),
    TipBlock(TipBlockId.separator),
    TipBlock(TipBlockId.implicit),
    TipBlock(TipBlockId.mods),
    TipBlock(TipBlockId.element),
    TipBlock(TipBlockId.passive),
    TipBlock(TipBlockId.skills),
    TipBlock(TipBlockId.weight, place: TipPlace.detail),
    TipBlock(TipBlockId.origin, place: TipPlace.detail),
    TipBlock(TipBlockId.flavor, place: TipPlace.detail),
  ]);

  static List<TipBlock> _complete(List<TipBlock> blocks) {
    final seen = <TipBlockId>{};
    final out = [
      for (final b in blocks)
        if (seen.add(b.id)) b
    ];
    for (final id in TipBlockId.values) {
      if (!seen.contains(id)) out.add(TipBlock(id, place: TipPlace.hidden));
    }
    return out;
  }

  /// Blocks shown in [place], in order.
  List<TipBlock> at(TipPlace place) =>
      [for (final b in blocks) if (b.place == place) b];

  TipBlock of(TipBlockId id) => blocks.firstWhere((b) => b.id == id);

  /// [id] moved [delta] places (clamped).
  ItemTipLayout move(TipBlockId id, int delta) {
    final l = [...blocks];
    final i = l.indexWhere((b) => b.id == id);
    final j = (i + delta).clamp(0, l.length - 1);
    if (i == j) return this;
    l.insert(j, l.removeAt(i));
    return ItemTipLayout(l);
  }

  /// [id] replaced by [block].
  ItemTipLayout put(TipBlock block) =>
      ItemTipLayout([for (final b in blocks) b.id == block.id ? block : b]);

  /// Parses the JSON file; unknown ids are skipped. Throws on bad JSON.
  static ItemTipLayout parse(String text) {
    final m = jsonDecode(text) as Map<String, Object?>;
    final raw = (m['blocks'] as List?) ?? const [];
    return ItemTipLayout([
      for (final e in raw.whereType<Map<String, Object?>>())
        if (TipBlockId.parse(e['id'] as String?) case final id?)
          TipBlock(id,
              place: TipPlace.parse(e['place'] as String?),
              when: TipWhen.parse(e['when'] as String?)),
    ]);
  }

  String toJson() {
    final rows = [for (final b in blocks) '    ${jsonEncode(b.toJson())}'];
    return '{\n  "version": 1,\n  "blocks": [\n${rows.join(',\n')}\n  ]\n}\n';
  }

  @override
  bool operator ==(Object other) {
    if (other is! ItemTipLayout || other.blocks.length != blocks.length) {
      return false;
    }
    for (var i = 0; i < blocks.length; i++) {
      if (blocks[i] != other.blocks[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(blocks);
}
