import '../../core/trailer/clean_frame.dart';
import 'main_dev.dart';

/// Composition root del modo tráiler (docs/specs/trailer_mode.md): el
/// build de desarrollo más el panel F9 de grabación. Nunca se publica:
/// `tool/release.ps1` compila `main_p2p.dart`.
/// `flutter run -d windows -t lib/app/flavors/main_trailer.dart`
Future<void> main() {
  CleanFrame.readEnvironment();
  return runDevApp(trailerMode: true);
}
