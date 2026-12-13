// `dart:io` en escritorio; en web la página FICHAS no guarda en disco
// (docs/specs/item_tip_blocks.md § 5).
export 'item_tip_writer_stub.dart'
    if (dart.library.io) 'item_tip_writer_io.dart';
