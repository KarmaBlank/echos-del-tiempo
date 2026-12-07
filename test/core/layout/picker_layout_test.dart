import 'dart:io';

import 'package:echos_del_tiempo/app/design/ds_picker_template.dart';
import 'package:echos_del_tiempo/core/layout/layout_catalog.dart';
import 'package:echos_del_tiempo/core/layout/layout_doc.dart';
import 'package:echos_del_tiempo/core/layout/layout_validator.dart';
import 'package:flutter_test/flutter_test.dart';

/// PICKER (elegir mundo / personaje) como layout editable
/// (design_system.md § 6.6, editor_layout.md § 4).
void main() {
  final spec = PickerLayout.spec;
  final file = File('assets/layouts/picker.layout.yaml');

  test('el YAML del repo es el layout por defecto en código', () {
    final repo = LayoutDoc.parse(file.readAsStringSync());
    expect(repo.sameAs(spec.defaults), isTrue, reason: repo.encode());
    expect(LayoutValidator.validateStatic(repo, spec), isEmpty);
    final manifest = File(LayoutCatalog.manifestPath).readAsStringSync();
    expect(manifest, contains('picker: picker.layout.yaml'));
  });
}
