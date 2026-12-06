import 'package:material_ui/material_ui.dart';

import 'proto_colors.dart';
import 'retro_bar.dart';

/// `bar('hp', ...)`: barra de vida `#2ed573` de 6 px.
Widget hpBar(num value, num max) =>
    RetroBar(value: value, max: max, color: ProtoColors.hp);

/// `bar('mp', ...)`: barra de maná `#1e90ff` de 6 px.
Widget mpBar(num value, num max) =>
    RetroBar(value: value, max: max, color: ProtoColors.mp);

/// Barra de ULT de 5 px: `#a29bfe` cargando, `#e84393` al 100%.
Widget ultBar(double ult) => RetroBar(
    value: ult.floorToDouble(),
    max: 100,
    height: 5,
    color: ult >= 100 ? ProtoColors.pink : ProtoColors.violet);
