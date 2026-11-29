import 'dart:ffi';
import 'dart:io';

import 'package:dart3d/dart3d.dart';
import 'package:dartnative/dartnative.dart';

import 'app_route.dart';
import 'dartnative_plugin_registrant.dart';
import 'dice_table.dart';
import 'hero_screen.dart';
import 'showcase_scene.dart';

void main() {
  DartNativePluginRegistrant.registerAll();
  _applyBackendDefine();
  runApp(const Dart3dExampleApp());
}

/// `--dart-define=DART3D_BACKEND=auto|opengl|vulkan` picks the Filament
/// backend on Android. Forwarded to the JNI shim before any SceneView
/// exists; the engine reads it once at construction.
void _applyBackendDefine() {
  if (!Platform.isAndroid) return;
  final pref = switch (const String.fromEnvironment('DART3D_BACKEND')) {
    'opengl' || 'gl' => 1,
    'vulkan' => 2,
    _ => 0,
  };
  DynamicLibrary.open('libdart3d_jni.so')
      .lookupFunction<Void Function(Int32), void Function(int)>(
        'Dart3dSetBackend',
      )(pref);
}

/// The dart3d example app: a clean 3-tab shell hosting:
/// - **Home** (`hero_screen.dart`): spinning 3D DartNative logo + CTAs.
/// - **Dice** (`dice_table.dart`): Mythic Dice parser + 3D physics overlay.
/// - **Explorer** (`showcase_scene.dart`): categorized 3D scene browser.
///
/// Optional boot defines: `DART3D_SCENE=home|dice|explorer`,
/// `DART3D_MODEL=<label>`, `DART3D_QUALITY=low|medium|high`,
/// `DART3D_BACKEND=auto|opengl|vulkan`, `DART3D_STATS=1`.
class Dart3dExampleApp extends StatefulWidget {
  const Dart3dExampleApp({super.key});

  static const _bootScene = String.fromEnvironment(
    'DART3D_SCENE',
    defaultValue: 'home',
  );
  static const _bootModel = String.fromEnvironment('DART3D_MODEL');
  static const _bootQuality = String.fromEnvironment('DART3D_QUALITY');

  static SceneQuality? get bootQuality => switch (_bootQuality) {
    'low' => SceneQuality.low,
    'medium' => SceneQuality.medium,
    'high' => SceneQuality.high,
    _ => null,
  };

  @override
  State<Dart3dExampleApp> createState() => _Dart3dExampleAppState();
}

class _Dart3dExampleAppState extends State<Dart3dExampleApp> {
  final _route = AppRoute.boot(
    scene: Dart3dExampleApp._bootScene,
    model: Dart3dExampleApp._bootModel,
  );

  void _selectScreen(AppScreen next) => setState(() => _route.select(next));

  void _selectIndex(int index) => setState(() => _route.selectIndex(index));

  @override
  Widget build(BuildContext context) {
    final quality = Dart3dExampleApp.bootQuality;
    // Mount only the active tab so one native SceneView GPU surface exists
    // at a time (prevents Android SurfaceView overlap and triple allocation).
    final Widget body = switch (_route.screen) {
      AppScreen.home => HeroScreen(quality: quality, onOpen: _selectScreen),
      AppScreen.dice => DiceTableScreen(quality: quality),
      AppScreen.explorer => ShowcaseScreen(
        initialLabel: Dart3dExampleApp._bootModel.isEmpty
            ? null
            : Dart3dExampleApp._bootModel,
        quality: quality,
      ),
    };

    return Scaffold(
      brightness: Brightness.dark,
      backgroundColor: const Color(0xFF090E12),
      body: body,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _route.tabIndex,
        onTap: _selectIndex,
        backgroundColor: Platform.isAndroid ? const Color(0xFF0D1217) : null,
        indicatorColor: Platform.isAndroid ? const Color(0xFF1F2F18) : null,
        selectedIconColor: const Color(0xFFA1EA5A),
        iconColor: const Color(0xFF8B949E),
        selectedLabelFontStyle: const TextStyle(
          color: Color(0xFFA1EA5A),
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        labelFontStyle: const TextStyle(
          color: Color(0xFF8B949E),
          fontSize: 12,
        ),
        items: const [
          BottomNavigationBarItem(
            label: 'Home',
            icon: Icon(CupertinoIcons.sparkles),
          ),
          BottomNavigationBarItem(
            label: 'Dice',
            icon: Icon(CupertinoIcons.cube_fill),
          ),
          BottomNavigationBarItem(
            label: 'Explorer',
            icon: Icon(CupertinoIcons.square_grid_2x2_fill),
          ),
        ],
      ),
    );
  }
}
