// Icon sizes (design_system.md § Íconos): an icon next to text is never
// taller than the text's cap height, in whole steps of DsSizes.iconSm
// (half step DsSizes.iconXs for small text).
import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('inline icons never outgrow the cap height of their text', () {
    for (var fs = 6.0; fs <= 96; fs += 1) {
      final sz = DsUiIcon.inlineFor(fs);
      expect(sz % DsSizes.iconXs, 0, reason: 'fs $fs');
      expect(sz, greaterThanOrEqualTo(DsSizes.iconXs));
      if (sz > DsSizes.iconXs) {
        expect(sz, lessThanOrEqualTo(fs * DsSizes.iconInlineRatio),
            reason: 'fs $fs → $sz');
      }
    }
    expect(const DsUiIcon(DsIcon.star).size, DsSizes.iconSm);
  });
}
