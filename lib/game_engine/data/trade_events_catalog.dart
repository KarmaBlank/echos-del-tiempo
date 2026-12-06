// Trade events catalog (docs/specs/trade_events.md): the event
// legendaries, the weather fish table and the collection books. Names are
// es-AR source text; the UI resolves `data.tradeEvents.<id>.name`.

import '../models/sky.dart' show Weather;
import 'biomes_catalog.dart';

/// A legendary that only shows up as a raft event (§ 2).
class TradeLegendDef {
  const TradeLegendDef(this.id, this.name, this.biome,
      {required this.weathers,
      required this.from,
      required this.to,
      required this.hp,
      required this.credits,
      required this.lore});

  final String id, name, biome, lore;

  /// Weathers of the biome it rises in.
  final Set<Weather> weathers;

  /// Day window (fraction of the day, `from <= f < to`).
  final double from, to;

  /// Stamina pool and full reward.
  final int hp, credits;

  String get textKey => 'data.tradeEvents.$id.name';
  String get trophy => 'trophy:$id';

  bool allows(Weather w, double dayFrac) =>
      weathers.contains(w) && dayFrac >= from && dayFrac < to;
}

const _any = {
  Weather.despejado,
  Weather.lluvia,
  Weather.tormenta,
  Weather.fog,
  Weather.snow
};

/// Three legendaries per biome (15). Stamina / credits by biome tier.
const kTradeLegends = <String, TradeLegendDef>{
  'leg_bosque_alba': TradeLegendDef(
      'leg_bosque_alba', 'Carpa del Alba Repetida', kBosque,
      weathers: {Weather.despejado, Weather.fog},
      from: 0, to: 0.35, hp: 900, credits: 2500,
      lore: 'Cada amanecer nada el mismo círculo: ya lo pescaron mañana.'),
  'leg_bosque_lluvia': TradeLegendDef(
      'leg_bosque_lluvia', 'Lucio de la Lluvia Antigua', kBosque,
      weathers: {Weather.lluvia, Weather.tormenta},
      from: 0, to: 1, hp: 900, credits: 2500,
      lore: 'Solo sube cuando llueve el agua de otra era.'),
  'leg_bosque_raiz': TradeLegendDef(
      'leg_bosque_raiz', 'Bagre de la Raíz Primera', kBosque,
      weathers: _any, from: 0.6, to: 1, hp: 900, credits: 2500,
      lore: 'Duerme bajo las raíces del primer árbol que existirá.'),
  'leg_ruinas_engranaje': TradeLegendDef(
      'leg_ruinas_engranaje', 'Esturión de Engranajes', kRuinas,
      weathers: _any, from: 0.3, to: 0.7, hp: 1100, credits: 3200,
      lore: 'Un mecanismo magitec que aprendió a nadar.'),
  'leg_ruinas_campana': TradeLegendDef(
      'leg_ruinas_campana', 'Pez de la Campana Muda', kRuinas,
      weathers: {Weather.fog}, from: 0, to: 1, hp: 1100, credits: 3200,
      lore: 'Suena una campana que todavía no fundieron.'),
  'leg_ruinas_runa': TradeLegendDef(
      'leg_ruinas_runa', 'Anguila de la Runa Final', kRuinas,
      weathers: {Weather.tormenta}, from: 0, to: 1, hp: 1100, credits: 3200,
      lore: 'Los rayos encienden la runa que escribió el futuro.'),
  'leg_cavernas_hielo': TradeLegendDef(
      'leg_cavernas_hielo', 'Trucha del Hielo Eterno', kCavernas,
      weathers: {Weather.snow, Weather.despejado},
      from: 0, to: 1, hp: 1300, credits: 4000,
      lore: 'Un frío que ya pasó y vuelve a pasar.'),
  'leg_cavernas_eco': TradeLegendDef(
      'leg_cavernas_eco', 'Raya del Eco Hondo', kCavernas,
      weathers: _any, from: 0.65, to: 1, hp: 1300, credits: 4000,
      lore: 'Su eco llega al anzuelo un día antes que ella.'),
  'leg_cavernas_cristal': TradeLegendDef(
      'leg_cavernas_cristal', 'Lenguado de Cristal Viejo', kCavernas,
      weathers: {Weather.fog}, from: 0, to: 1, hp: 1300, credits: 4000,
      lore: 'Transparente como un recuerdo que no se puede tocar.'),
  'leg_grieta_brasa': TradeLegendDef(
      'leg_grieta_brasa', 'Dorado de la Brasa Quieta', kGrieta,
      weathers: {Weather.despejado}, from: 0.35, to: 0.75,
      hp: 1500, credits: 5000,
      lore: 'Arde con el fuego que apagó el pasado.'),
  'leg_grieta_ceniza': TradeLegendDef(
      'leg_grieta_ceniza', 'Salamandra de Ceniza Futura', kGrieta,
      weathers: _any, from: 0, to: 0.3, hp: 1500, credits: 5000,
      lore: 'Nace de la ceniza de un incendio que va a ocurrir.'),
  'leg_grieta_trueno': TradeLegendDef(
      'leg_grieta_trueno', 'Bagre del Trueno Magitec', kGrieta,
      weathers: {Weather.tormenta, Weather.lluvia},
      from: 0, to: 1, hp: 1500, credits: 5000,
      lore: 'Una máquina antigua lo alimenta con relámpagos.'),
  'leg_abismo_reloj': TradeLegendDef(
      'leg_abismo_reloj', 'Leviatán del Reloj Detenido', kAbismo,
      weathers: _any, from: 0.45, to: 0.55, hp: 1800, credits: 6500,
      lore: 'Solo aparece en el instante en que el reloj no avanza.'),
  'leg_abismo_niebla': TradeLegendDef(
      'leg_abismo_niebla', 'Medusa de la Niebla del Mañana', kAbismo,
      weathers: {Weather.fog, Weather.snow}, from: 0, to: 1,
      hp: 1800, credits: 6500,
      lore: 'Brilla con la luz de un día que ya está escrito.'),
  'leg_abismo_fin': TradeLegendDef(
      'leg_abismo_fin', 'Pez del Último Eco', kAbismo,
      weathers: _any, from: 0.8, to: 1, hp: 1800, credits: 6500,
      lore: 'Lo último que nadará: por eso ya nadó siempre.'),
};

/// Legendaries of [biome] (catalog order).
List<TradeLegendDef> legendsOf(String biome) =>
    [for (final l in kTradeLegends.values) if (l.biome == biome) l];

/// New materials of the events (registered in kSmithMaterials).
const kGemChrono = 'gem_chrono';
const kGeode = 'geode';
const kGeodeCore = 'geode_core';
const kHybridSeed = 'hybrid_seed';

/// Collection books (§ 15): id → pages (trophy keys).
final kTradeBooks = <String, List<String>>{
  'legends': [for (final l in kTradeLegends.values) l.trophy],
  'gems': const ['item:$kGemChrono', 'item:$kGeodeCore', 'item:$kHybridSeed'],
  'fairs': const ['contest:fish', 'contest:vein'],
};
