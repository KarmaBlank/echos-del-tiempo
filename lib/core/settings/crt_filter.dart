import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'graphics.dart';

/// Parámetros del shader para un nivel (docs/specs/settings.md § 3.2).
@immutable
class CrtParams {
  const CrtParams({
    required this.scan,
    required this.mask,
    required this.bloom,
    required this.vignette,
    required this.curve,
    this.bezel = 0,
    this.tube = 0,
  });

  /// [curve]: curvatura de barril (remuestrea la imagen; hoy 0 en todos
  /// los niveles). [bezel]: radio de las esquinas redondeadas del "tubo"
  /// (fracción del lado menor), que oscurece sin mover píxeles.
  /// [tube]: curvatura *visual* del tubo (v0.49.82): las scanlines
  /// siguen el barril `c·(1 + k·|c|²)` y el borde del vidrio es curvo
  /// (negro fuera, sombreado adentro), sin mover ni remuestrear ningún
  /// píxel: el texto queda nítido y los clics no cambian.
  final double scan, mask, bloom, vignette, curve, bezel, tube;

  /// Factor medio con que el filtro multiplica la imagen (espejo de
  /// `crt_overlay.frag` en una grilla de 1280×720): scanlines y máscara
  /// analíticos, viñeta, bisel y tubo muestreados.
  double get meanFactor {
    const w = 1280.0, h = 720.0, nx = 128, ny = 72;
    var sum = 0.0;
    for (var j = 0; j < ny; j++) {
      for (var i = 0; i < nx; i++) {
        final px = (i + 0.5) * w / nx, py = (j + 0.5) * h / ny;
        final cx = px / w - 0.5, cy = py / h - 0.5;
        final r2 = cx * cx + cy * cy;
        var f = 1 - vignette * _smooth(0.08, 0.5, r2);
        f *= _bezelAt(px, py, w, h);
        f *= _tubeAt(cx, cy);
        sum += f;
      }
    }
    return (1 - scan / 2) * (1 - 2 * mask / 3) * sum / (nx * ny);
  }

  /// Ganancia que devuelve el brillo medio que se comen scanlines,
  /// máscara, viñeta y bordes (v0.49.82: NORMAL y FUERTE oscurecían).
  /// En el overlay va como una pasada `colorDodge` (`dst / (1 - s)`).
  double get gain => _gains[this] ??= 1 / meanFactor;

  static final _gains = Expando<double>('crtGain');

  static double _smooth(double a, double b, double x) {
    final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  double _bezelAt(double px, double py, double w, double h) {
    if (bezel <= 0) return 1;
    final r = bezel * math.min(w, h);
    final qx = (px - w / 2).abs() - (w / 2 - r);
    final qy = (py - h / 2).abs() - (h / 2 - r);
    final d = math.sqrt(math.pow(math.max(qx, 0.0), 2) +
            math.pow(math.max(qy, 0.0), 2)) +
        math.min(math.max(qx, qy), 0.0) -
        r;
    final edge = 1 - _smooth(-1.5, 0, d);
    final shade = 1 - 0.3 * _smooth(-r * 0.6, 0, d);
    return edge * shade;
  }

  double _tubeAt(double cx, double cy) {
    if (tube <= 0) return 1;
    final f = 1 + tube * (cx * cx + cy * cy);
    final d = math.min(0.5 - (cx * f).abs(), 0.5 - (cy * f).abs());
    final rim = _smooth(0, 0.002, d);
    final shade = 1 - 0.35 * (1 - _smooth(0, tube * 0.6, d));
    return rim * shade;
  }

  /// `null` = APAGADO.
  static CrtParams? of(CrtLevel level) => switch (level) {
        CrtLevel.off => null,
        // SUAVE (por defecto desde v0.49.9): apenas un toque retro,
        // scanlines tenues, sin curvatura ni bisel y casi sin oscurecer.
        CrtLevel.soft => const CrtParams(
            scan: 0.08, mask: 0.03, bloom: 0.10, vignette: 0.06, curve: 0),
        // NORMAL (por defecto desde v0.49.82): tubo curvo visual y bisel
        // chico; `curve` (remuestreo) sigue en 0 porque ensucia la fuente
        // pixel (settings.md § 3.2).
        CrtLevel.normal => const CrtParams(
            scan: 0.24,
            mask: 0.09,
            bloom: 0.25,
            vignette: 0.25,
            curve: 0,
            bezel: 0.02,
            tube: 0.03),
        // FUERTE (por defecto de v0.8.2 a v0.49.8): el look marcado sin
        // remuestrear; la "pantalla curva" la dan las esquinas
        // redondeadas del bisel y la viñeta.
        CrtLevel.strong => const CrtParams(
            scan: 0.38,
            mask: 0.16,
            bloom: 0.40,
            vignette: 0.40,
            curve: 0,
            bezel: 0.035,
            tube: 0.06),
      };

  /// Px físicos por scanline para una pantalla de [physicalHeight] px:
  /// ~240 líneas, al menos 2 px (3 px en 720p).
  static double lineFor(double physicalHeight) =>
      math.max(2, (physicalHeight / 240).roundToDouble());

  /// Px físicos por columna de la rejilla RGB.
  static double maskWidthFor(double devicePixelRatio) =>
      math.max(1, devicePixelRatio.roundToDouble());

  /// Los uniformes después de `uSize` (mismo orden en los dos shaders;
  /// `uBezel`, `uTube` y `uGain` van al final).
  List<double> uniforms(double line, double maskW) =>
      [scan, mask, bloom, vignette, curve, line, maskW, bezel, tube, gain];
}

/// Punto del contenido que se ve en el punto [p] de la pantalla con la
/// curvatura [k] (la misma deformación que `crt.frag`).
Offset crtWarp(Offset p, Size size, double k) {
  if (k == 0 || size.isEmpty) return p;
  final cx = p.dx / size.width - 0.5, cy = p.dy / size.height - 0.5;
  final f = 1 + k * (cx * cx + cy * cy);
  return Offset((0.5 + cx * f) * size.width, (0.5 + cy * f) * size.height);
}

/// Los dos programas (cargan una vez).
class CrtShaders {
  CrtShaders(this.filter, this.overlay);

  /// `crt.frag` (con ImageFilter.shader, Impeller).
  final ui.FragmentProgram? filter;

  /// `crt_overlay.frag` (encima, multiplicando; sin Impeller).
  final ui.FragmentProgram? overlay;

  static Future<CrtShaders>? _loading;

  /// Lo ya cargado (sin esperar), o `null` si todavía no terminó.
  static CrtShaders? loaded;

  /// Lo que se pudo cargar (o nada: sin filtro).
  static Future<CrtShaders> load() => _loading ??= () async {
        Future<ui.FragmentProgram?> one(String asset) async {
          try {
            return await ui.FragmentProgram.fromAsset(asset);
          } catch (e) {
            debugPrint('CRT: no se pudo cargar $asset: $e');
            return null;
          }
        }

        // El overlay primero: funciona con Skia y con Impeller. Desde el
        // SDK 3.50, `ImageFilter.shader` sobre la app entera en Windows
        // podía dibujar sin efecto (el CRT parecía APAGADO en todo nivel);
        // el filtro queda solo de respaldo si el overlay no carga.
        final overlay = await one('shaders/crt_overlay.frag');
        final filter = overlay == null && shaderFilterSupported
            ? await one('shaders/crt.frag')
            : null;
        return loaded = CrtShaders(filter, overlay);
      }();

  /// El motor puede filtrar con shaders (Impeller).
  static bool get shaderFilterSupported {
    try {
      return ui.ImageFilter.isShaderFilterSupported;
    } catch (_) {
      return false;
    }
  }
}

/// Rect (coordenadas globales, px lógicos) del área de juego del marco
/// (`WorldFrameLayout`, v0.49.88): con un rect, el overlay CRT (tubo,
/// bisel, viñeta y scanlines) se dibuja solo ahí y las bandas de UI
/// quedan nítidas y sin curvar. `null` = toda la ventana.
final crtViewport = ValueNotifier<Rect?>(null);

/// Publica en [crtViewport] el rect global de [child] mientras exista.
class CrtViewportReporter extends SingleChildRenderObjectWidget {
  const CrtViewportReporter({super.key, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderCrtViewport();
}

class _RenderCrtViewport extends RenderProxyBox {
  Rect? _last;
  bool _scheduled = false;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final r = localToGlobal(Offset.zero) & size;
    if (r == _last || _scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!attached) return;
      _last = localToGlobal(Offset.zero) & size;
      crtViewport.value = _last;
    });
  }

  @override
  void detach() {
    if (crtViewport.value == _last) crtViewport.value = null;
    _last = null;
    super.detach();
  }
}

/// Filtro retro CRT sobre [child] (toda la app: `MaterialApp.builder`).
/// La estructura de widgets es la misma con el filtro prendido o
/// apagado: cambiar el nivel nunca reconstruye lo de abajo.
class CrtFilter extends StatefulWidget {
  const CrtFilter({super.key, required this.level, required this.child});

  final CrtLevel level;
  final Widget child;

  @override
  State<CrtFilter> createState() => CrtFilterState();
}

class CrtFilterState extends State<CrtFilter> {
  CrtShaders? _shaders;

  /// Qué camino usa ahora (tests y diagnóstico).
  String get mode {
    final p = CrtParams.of(widget.level);
    if (p == null) return 'off';
    if (_shaders?.overlay != null) return 'overlay';
    if (_shaders?.filter != null) return 'filter';
    return 'none';
  }

  ui.FragmentShader? _filterShader;
  ui.ImageFilter? _imageFilter;
  (CrtLevel, double, double)? _filterKey;

  @override
  void initState() {
    super.initState();
    _shaders = CrtShaders.loaded;
    if (_shaders != null) return;
    unawaited(CrtShaders.load().then((s) {
      if (mounted) setState(() => _shaders = s);
    }));
  }

  @override
  void dispose() {
    _filterShader?.dispose();
    super.dispose();
  }

  ui.ImageFilter? _filterFor(CrtParams p, double line, double maskW) {
    final program = _shaders?.filter;
    if (program == null) return null;
    final key = (widget.level, line, maskW);
    if (_filterKey == key && _imageFilter != null) return _imageFilter;
    _filterShader?.dispose();
    final sh = program.fragmentShader();
    final u = p.uniforms(line, maskW);
    // 0 y 1 son `uSize` (los pone el motor).
    for (var i = 0; i < u.length; i++) {
      sh.setFloat(2 + i, u[i]);
    }
    _filterShader = sh;
    _filterKey = key;
    try {
      // Con mucha curvatura, vecino más cercano duplica y saltea columnas
      // de la fuente pixel: con curva se muestrea bilineal (§ 3.2). Sin
      // curva (todos los niveles desde v0.8.2), vecino más cercano.
      return _imageFilter = ui.ImageFilter.shader(sh,
          filterQuality: p.curve >= 0.04 ? FilterQuality.low : FilterQuality.none);
    } catch (e) {
      debugPrint('CRT: ImageFilter.shader falló: $e');
      return _imageFilter = null;
    }
  }

  static final _identity = ui.ImageFilter.matrix(Matrix4.identity().storage);

  @override
  Widget build(BuildContext context) {
    final p = CrtParams.of(widget.level);
    final mq = MediaQuery.maybeOf(context);
    final dpr = mq?.devicePixelRatio ?? 1;
    final h = (mq?.size.height ?? 720) * dpr;
    final line = CrtParams.lineFor(h);
    final maskW = CrtParams.maskWidthFor(dpr);
    final filter = p == null || _shaders?.overlay != null
        ? null
        : _filterFor(p, line, maskW);
    final overlay = p == null || filter != null ? null : _shaders?.overlay;
    return _CrtHitWarp(
      curve: filter == null ? 0 : p!.curve,
      child: ImageFiltered(
        enabled: filter != null,
        imageFilter: filter ?? _identity,
        child: CustomPaint(
          foregroundPainter: overlay == null
              ? null
              : _OverlayPainter(overlay, p!, line, maskW, dpr),
          child: widget.child,
        ),
      ),
    );
  }
}

/// `crt_overlay.frag` encima de todo, multiplicando.
class _OverlayPainter extends CustomPainter {
  _OverlayPainter(this.program, this.params, this.line, this.maskW, this.dpr)
      : super(repaint: crtViewport);

  final ui.FragmentProgram program;
  final CrtParams params;
  final double line, maskW, dpr;

  @override
  void paint(Canvas canvas, Size full) {
    // Solo el área de juego del marco, si hay (v0.49.88).
    final area = (crtViewport.value ?? Offset.zero & full)
        .intersect(Offset.zero & full);
    if (area.isEmpty) return;
    final size = area.size;
    canvas.save();
    canvas.clipRect(area);
    canvas.translate(area.left, area.top);
    final sh = program.fragmentShader()
      ..setFloat(0, size.width * dpr)
      ..setFloat(1, size.height * dpr);
    final u = params.uniforms(line, maskW);
    for (var i = 0; i < u.length; i++) {
      sh.setFloat(2 + i, u[i]);
    }
    sh
      ..setFloat(2 + u.length, area.left * dpr)
      ..setFloat(3 + u.length, area.top * dpr);
    // Primero la ganancia (`dst / (1 - s)`, sin capa extra), después el
    // patrón multiplicando: el brillo medio queda como sin filtro.
    final g = params.gain;
    if (g > 1.001) {
      final v = 1 - 1 / g;
      canvas.drawRect(
          Offset.zero & size,
          Paint()
            ..color = Color.fromARGB(255, (v * 255).round(), (v * 255).round(),
                (v * 255).round())
            ..blendMode = BlendMode.colorDodge);
    }
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = sh
          ..blendMode = BlendMode.multiply);
    canvas.restore();
    sh.dispose();
  }

  @override
  bool shouldRepaint(_OverlayPainter old) =>
      old.program != program ||
      old.params != params ||
      old.line != line ||
      old.maskW != maskW ||
      old.dpr != dpr;
}

/// Con curvatura, los clics van al punto del contenido que se ve bajo el
/// puntero (la misma deformación del shader).
class _CrtHitWarp extends SingleChildRenderObjectWidget {
  const _CrtHitWarp({required this.curve, super.child});

  final double curve;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderCrtHitWarp(curve);

  @override
  void updateRenderObject(BuildContext context, RenderCrtHitWarp r) =>
      r.curve = curve;
}

/// Ver [_CrtHitWarp].
class RenderCrtHitWarp extends RenderProxyBox {
  RenderCrtHitWarp(this.curve);

  double curve;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (curve == 0 || !size.contains(position)) {
      return super.hitTest(result, position: position);
    }
    final w = crtWarp(position, size, curve);
    return result.addWithPaintOffset(
      offset: position - w,
      position: position,
      hitTest: (r, p) => super.hitTest(r, position: p),
    );
  }
}
