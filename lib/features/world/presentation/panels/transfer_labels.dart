import '../../../../app/design/design.dart';
import '../world_strings.dart';

/// Translated texts of the TRASPASO template (ui_minimal.md § 9).
DsTransferLabels transferLabels(Strings s) => DsTransferLabels(
      give: s.t('ui.town.transfer.give'),
      take: s.t('ui.town.transfer.take'),
      all: s.t('ui.town.transfer.all'),
      detail: s.t('ui.town.transfer.detail'),
      pick: s.t('ui.town.transfer.pick'),
    );
