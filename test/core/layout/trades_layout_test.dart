import 'dart:io';

import 'package:echos_del_tiempo/app/design/ds_lane_tree.dart';
import 'package:echos_del_tiempo/core/layout/layout_catalog.dart';
import 'package:echos_del_tiempo/core/layout/layout_doc.dart';
import 'package:echos_del_tiempo/core/layout/layout_validator.dart';
import 'package:flutter_test/flutter_test.dart';

/// OFICIOS (branch tree) as an editable layout (editor_layout.md § 4).
void main() {
  final spec = BranchTreeLayout.spec;
  final file = File('assets/layouts/trades.layout.yaml');

  test('the repo YAML is the default layout in code', () {
    final repo = LayoutDoc.parse(file.readAsStringSync());
    expect(repo.sameAs(spec.defaults), isTrue, reason: repo.encode());
    expect(LayoutValidator.validateStatic(repo, spec), isEmpty);
    final manifest = File(LayoutCatalog.manifestPath).readAsStringSync();
    expect(manifest, contains('trades: trades.layout.yaml'));
  });
}
