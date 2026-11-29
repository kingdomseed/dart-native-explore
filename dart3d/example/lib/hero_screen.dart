/// The Home hero tab: the spinning 3D DartNative logo on a dark stage,
/// orbiting slowly and breathing its own gradient glow, with touch-drag
/// orbit and direct buttons into the Mythic Dice roller and 3D Explorer.
library;

import 'dart:io';
import 'dart:math';

import 'package:dart3d/dart3d.dart';
import 'package:dartnative/dartnative.dart';
import 'package:vector_math/vector_math.dart' show Vector3;

import 'app_route.dart';
import 'dn_logo_stage.dart';
import 'hero_motion.dart';
import 'hero_scene.dart';

const _bg = Color(0xFF090E12);
const _text = Color(0xFFEFF2F5);
const _text2 = Color(0xFFB2B8BF);
const _muted = Color(0xFF757B81);
const _accent = Color(0xFFA1EA5A);
const _accentInk = Color(0xFF121F05);

const _brandGradient = LinearGradient(
  colors: [
    Color(0xFFFA60A6),
    Color(0xFFEF388B),
    Color(0xFFE99173),
    Color(0xFFD7BA52),
    Color(0xFFB5C75E),
  ],
  stops: [0, 0.26, 0.48, 0.72, 1],
);

/// Staggered entrance curve over the [begin]–[end] slice of the entrance clock.
class _ExpoOutInterval extends Curve {
  const _ExpoOutInterval(this.begin, this.end);
  final double begin;
  final double end;

  @override
  double transform(double t) =>
      heroEase(((t - begin) / (end - begin)).clamp(0.0, 1.0));
}

/// 10 Hz glow update cap: keeps material re-sends lightweight while the
/// 4.8 s breath stays smooth.
const double _kGlowHz = 10.0;

/// The Home tab. [onOpen] switches directly to [AppScreen.dice] or
/// [AppScreen.explorer].
class HeroScreen extends StatefulWidget {
  const HeroScreen({super.key, required this.onOpen, this.quality});

  final void Function(AppScreen screen) onOpen;
  final SceneQuality? quality;

  @override
  State<HeroScreen> createState() => _HeroScreenState();
}

class _HeroScreenState extends State<HeroScreen> with TickerProviderStateMixin {
  final _controller = SceneController();
  final _orbit = HeroOrbit();
  static const _stage = DnLogoStage.hero;
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  late final Ticker _ticker = createTicker(_onTick);

  HeroScene? _scene;
  bool _loaded = false;
  bool _failed = false;
  double _framedAspect = 0;
  Duration _lastTick = Duration.zero;
  double _lastGlowAt = -1;
  double _lastGlow = -1;
  bool _entranceScaleDone = false;

  _DragSource? _dragOwner;
  final _focal = HeroFocalTracker();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.of(context).size;
    if (size.width <= 0 || size.height <= 0) return;
    final aspect = size.width / size.height;
    if (!_loaded) {
      _loaded = true;
      _entrance.forward();
      _load(aspect);
    } else if ((aspect - _framedAspect).abs() > 0.01) {
      _reframe(aspect);
    }
  }

  void _load(double aspect) {
    final scene = buildHeroScene(
      bytesFor: loadAssetBytes,
      stage: _stage,
      aspect: aspect,
      initialYaw: _orbit.yaw,
      initialPitch: _orbit.pitch,
      log: dnLog,
    );
    if (scene == null) {
      dnLog('dart3d: hero — logo asset failed to load; showing fallback');
      setState(() => _failed = true);
      return;
    }
    _scene = scene;
    _framedAspect = aspect;
    heroGlowOps(scene.document, scene.glowMaterials, 0);
    scene.document.nodes[scene.pivot]?.transform = TrsTransform(
      translation: scene.center.clone(),
      rotation: heroPivotRotation(_orbit.yaw, _orbit.pitch),
      scale: Vector3.all(1 / heroEntranceScale(0)),
    );
    _controller.loadDocument(scene.document);
    _lastGlow = 0;
    _ticker.start();
  }

  void _reframe(double aspect) {
    final scene = _scene;
    if (scene == null) return;
    _framedAspect = aspect;
    final pose = heroCameraPose(heroFramingFor(scene.frameRadius, aspect));
    _controller.setNodeTransforms([
      NodeTransform(scene.camera, translation: pose.$1, rotation: pose.$2),
    ]);
  }

  void _onTick(Duration elapsed) {
    final scene = _scene;
    if (scene == null) return;
    final dt = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    final t = elapsed.inMicroseconds / 1e6;
    _orbit.tick(dt.clamp(0.0, 0.1));

    Vector3? scale;
    if (!_entranceScaleDone) {
      scale = Vector3.all(1 / heroEntranceScale(t));
      if (t >= 1.0) _entranceScaleDone = true;
    }
    _controller.setNodeTransforms([
      NodeTransform(
        scene.pivot,
        rotation: heroPivotRotation(_orbit.yaw % (2 * pi), _orbit.pitch),
        scale: scale,
      ),
    ]);

    final glow = heroGlowAt(t, low: _stage.emissiveGlow, breathing: true);
    if ((glow - _lastGlow).abs() > 0.004 &&
        t - _lastGlowAt >= 1 / _kGlowHz - 0.002) {
      _controller.applyCommands(
        heroGlowOps(
          _controller.document ?? scene.document,
          scene.glowMaterials,
          glow,
        ),
      );
      _lastGlowAt = t;
      _lastGlow = glow;
    }
  }

  void _dragBy(_DragSource source, Offset delta) {
    _dragOwner ??= source;
    if (_dragOwner != source) return;
    _orbit.drag(delta.dx, delta.dy);
  }

  void _endDrag() {
    _dragOwner = null;
    _focal.end();
    _orbit.release();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _entrance.dispose();
    _controller.dispose();
    super.dispose();
  }

  Widget _rise(int startMs, Widget child) {
    const total = 1600.0;
    final anim = CurvedAnimation(
      parent: _entrance,
      curve: _ExpoOutInterval(
        startMs / total,
        min(1, (startMs + 850) / total),
      ),
    );
    return AnimatedBuilder(
      animation: anim,
      builder: (context, child) => IgnorePointer(
        ignoring: anim.value < 0.6,
        child: Opacity(
          opacity: anim.value,
          child: Transform.translate(
            offset: Offset(0, 26 * (1 - anim.value)),
            child: child,
          ),
        ),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final mono = Platform.isIOS ? 'Menlo' : 'monospace';
    final size = MediaQuery.of(context).size;
    final padding = MediaQuery.of(context).padding;
    final landscape = size.width >= size.height;
    final double wordmarkLeft =
        24 + (landscape ? max(padding.left, padding.top) : padding.left);
    final double copyLeft = landscape ? size.width / 2 : 24 + padding.left;
    final double copyRight =
        24.0 +
        (landscape ? max(padding.right, padding.top) + 16 : padding.right);
    // Keep bottom copy clear of the native tab bar on both platforms.
    final double bottomClearance =
        padding.bottom + (Platform.isIOS ? 24 : 16);

    return Container(
      color: _bg,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onPanStart: (_) => _dragOwner = null,
              onPanUpdate: (d) {
                if (d.pointerCount == 1) _dragBy(_DragSource.pan, d.delta);
              },
              onPanEnd: (_) => _endDrag(),
              onScaleStart: (d) => _focal.start(
                d.focalPoint.dx,
                d.focalPoint.dy,
                d.pointerCount,
              ),
              onScaleUpdate: (d) {
                final delta = _focal.update(
                  d.focalPoint.dx,
                  d.focalPoint.dy,
                  d.pointerCount,
                );
                if (delta != null) {
                  _dragBy(_DragSource.scale, Offset(delta.$1, delta.$2));
                }
              },
              onScaleEnd: (_) => _endDrag(),
              child: SceneView(
                controller: _controller,
                quality: widget.quality,
                backgroundColor: 0xFF090E12,
                showsStatistics: switch (
                    const String.fromEnvironment('DART3D_STATS')) {
                  '1' || 'true' => true,
                  _ => false,
                },
              ),
            ),
          ),
          Positioned(
            left: landscape ? size.width * 0.45 : 0,
            right: 0,
            bottom: 0,
            top: landscape ? 0 : size.height * 0.48,
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: landscape
                        ? Alignment.centerLeft
                        : Alignment.topCenter,
                    end: landscape
                        ? Alignment.centerRight
                        : Alignment.bottomCenter,
                    colors: const [Color(0x00090E12), Color(0xEB090E12)],
                    stops: const [0, 0.55],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: wordmarkLeft,
            top: padding.top + 14,
            child: const Text(
              'dart3d',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: _text,
                letterSpacing: -0.2,
              ),
            ),
          ),
          if (_failed)
            Positioned(
              left: landscape ? 24 : 0,
              right: landscape ? size.width / 2 : 0,
              top: padding.top + 56,
              height: landscape ? size.height * 0.6 : size.height * 0.3,
              child: const Center(
                child: Text(
                  '3D stage unavailable — the tabs below still work.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: _muted),
                ),
              ),
            ),
          Positioned(
            left: copyLeft,
            right: copyRight,
            top: landscape
                ? padding.top + 16
                : max(padding.top + 56, size.height * 0.36),
            bottom: bottomClearance,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: SingleChildScrollView(
                child: SizedBox(
                  width: landscape
                      ? min(size.width - copyLeft - copyRight, 320)
                      : size.width - copyLeft - copyRight,
                  child: _copy(mono, compact: landscape),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _copy(String mono, {bool compact = false}) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _rise(
        400,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 3,
              decoration: const BoxDecoration(
                gradient: _brandGradient,
                borderRadius: BorderRadius.all(Radius.circular(2)),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'NATIVE 3D ENGINE · FOR DARTNATIVE',
              style: TextStyle(
                fontFamily: mono,
                fontSize: 11,
                fontWeight: FontWeight.w500,
                letterSpacing: 1.3,
                color: _accent,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      _rise(
        520,
        Text(
          "Real 3D, on the platform's own GPU.",
          style: TextStyle(
            fontSize: compact ? 24 : 32,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
            height: 1.05,
            color: _text,
          ),
        ),
      ),
      if (!compact) const SizedBox(height: 14),
      if (!compact)
        _rise(
          640,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _prop(
                'Native renderers.',
                ' SceneKit on iOS, Filament on Android.',
              ),
              const SizedBox(height: 5),
              _prop(
                'One Dart scene graph.',
                ' flutter_scene 0.25 documents, loaded as-is.',
              ),
              const SizedBox(height: 5),
              _prop(
                'PBR, physics & Mythic Dice.',
                ' Drag the logo or jump straight in.',
              ),
            ],
          ),
        ),
      SizedBox(height: compact ? 16 : 20),
      _rise(
        740,
        Row(
          children: [
            Expanded(
              child: Button(
                onPressed: () => widget.onOpen(AppScreen.dice),
                shape: const StadiumBorder(),
                color: _accent,
                foregroundColor: _accentInk,
                height: 48,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                child: const Text('Roll Dice'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Button(
                onPressed: () => widget.onOpen(AppScreen.explorer),
                shape: const StadiumBorder(),
                color: const Color(0x22FFFFFF),
                foregroundColor: _text,
                height: 48,
                fontSize: 15,
                fontWeight: FontWeight.w500,
                child: const Text('Explore 3D'),
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _prop(String lead, String rest) => RichText(
    text: TextSpan(
      style: const TextStyle(fontSize: 14, color: _text2, height: 1.35),
      children: [
        TextSpan(
          text: lead,
          style: const TextStyle(fontWeight: FontWeight.w600, color: _text),
        ),
        TextSpan(text: rest),
      ],
    ),
  );
}

enum _DragSource { pan, scale }
