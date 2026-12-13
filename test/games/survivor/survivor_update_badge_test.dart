import 'dart:io';

import 'package:echos_del_tiempo/app/theme/retro_theme.dart';
import 'package:echos_del_tiempo/app/vigil_version.dart';
import 'package:echos_del_tiempo/core/update/release_info.dart';
import 'package:echos_del_tiempo/core/update/semver.dart';
import 'package:echos_del_tiempo/core/update/update_service.dart';
import 'package:echos_del_tiempo/games/survivor/presentation/survivor_update_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// docs/specs/vigil_distribution.md § "Actualización en el juego".

final _release = ReleaseInfo(
  tag: 'vigil-v0.2.0',
  version: const SemVer(0, 2, 0),
  notes: '',
  installer: ReleaseAsset(
      name: 'EcosDelTiempo-Vigilia-Setup-0.2.0.exe',
      url: Uri.parse('https://example.com/a.exe'),
      size: 100),
);

class _FakeUpdates implements UpdateService {
  _FakeUpdates(this.result, {this.canInstall = true});

  UpdateCheck result;
  int checks = 0;
  bool downloaded = false;

  @override
  final bool canInstall;

  @override
  SemVer get currentVersion => const SemVer(0, 1, 0);

  @override
  Future<UpdateCheck> check() async {
    checks++;
    return result;
  }

  @override
  Future<File> download(ReleaseInfo release,
      {DownloadProgress? onProgress}) async {
    downloaded = true;
    throw const UpdateFailure('x');
  }

  @override
  Future<void> installAndExit(File installer) async {}
}

/// Echoes the key and its args, so the test sees which text is shown.
String _t(String key, [Map<String, Object?> args = const {}]) =>
    args.isEmpty ? key : '$key$args';

Future<void> _pump(WidgetTester tester, UpdateService s,
    {bool autoCheck = true}) async {
  await tester.pumpWidget(MaterialApp(
    theme: RetroTheme.build(),
    home: Scaffold(
        body: Center(
            child: SurvivorUpdateBadge(service: s, t: _t, autoCheck: autoCheck))),
  ));
  await tester.pumpAndSettle();
}

void main() {
  test('Vigilia tiene versión propia, semver válida', () {
    expect(SemVer.tryParse(vigilVersion), isNotNull);
  });

  testWidgets('sin buscar: versión y botón de buscar', (tester) async {
    final s = _FakeUpdates(const UpToDate(current: SemVer(0, 1, 0)));
    await _pump(tester, s, autoCheck: false);
    expect(find.text('v0.1.0'), findsOneWidget);
    expect(s.checks, 0);
    await tester.tap(find.text('update.check'));
    await tester.pumpAndSettle();
    expect(s.checks, 1);
    expect(find.textContaining('update.up_to_date'), findsOneWidget);
  });

  testWidgets('versión nueva del canal: ACTUALIZAR', (tester) async {
    final s = _FakeUpdates(
        UpdateAvailable(current: const SemVer(0, 1, 0), release: _release));
    await _pump(tester, s);
    expect(find.textContaining('update.available'), findsOneWidget);
    expect(find.textContaining('v0.2.0'), findsOneWidget);
    await tester.tap(find.text('update.install'));
    await tester.pumpAndSettle();
    expect(s.downloaded, isTrue);
    expect(find.textContaining('update.failed'), findsOneWidget);
    expect(find.text('update.retry'), findsOneWidget);
  });

  testWidgets('fuera de Windows: avisa sin botón de instalar', (tester) async {
    final s = _FakeUpdates(
        UpdateAvailable(current: const SemVer(0, 1, 0), release: _release),
        canInstall: false);
    await _pump(tester, s);
    expect(find.textContaining('update.available_manual'), findsOneWidget);
    expect(find.text('update.install'), findsNothing);
  });

  testWidgets('sin red: no bloquea, ofrece reintentar', (tester) async {
    final s = _FakeUpdates(const UpdateCheckFailed('sin red'));
    await _pump(tester, s);
    expect(find.textContaining('update.failed'), findsOneWidget);
    await tester.tap(find.text('update.retry'));
    await tester.pumpAndSettle();
    expect(s.checks, 2);
  });
}
