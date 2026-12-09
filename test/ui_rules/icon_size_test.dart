// Icon sizes (design_system.md § Íconos): an icon next to text is never
// taller than the text's cap height, in whole steps of DsSizes.iconSm.
import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('inline icons never outgrow the cap height of their text', () {
    for (var fs = 6.0; fs <= 96; fs += 1) {
      final sz = DsUiIcon.inlineFor(fs);
      expect(sz % DsSizes.iconSm, 0, reason: 'fs $fs');
      expect(sz, greaterThanOrEqualTo(DsSizes.iconSm));
      if (sz > DsSizes.iconSm) {
        expect(sz, lessThanOrEqualTo(fs * DsSizes.iconInlineRatio),
            reason: 'fs $fs → $sz');
      }
    }
    expect(const DsUiIcon(DsIcon.star).size, DsSizes.iconSm);
  });
}
