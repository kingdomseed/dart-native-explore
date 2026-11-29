/// The example app's 3-tab routing, kept free of widgets so it can be
/// unit tested: Home (spinning 3D DartNative logo), Dice (Mythic Dice
/// parser + 3D physics overlay), and Explorer (interactive 3D scenes).
library;

/// The app's top-level tabs.
enum AppScreen {
  /// The launch hero — spinning 3D DartNative logo and quick actions.
  home,

  /// The Mythic Dice roller and 3D obsidian dice tray.
  dice,

  /// The interactive 3D graphics & scene explorer.
  explorer,
}

/// The active tab and transitions between tabs.
final class AppRoute {
  /// Boots from the `DART3D_SCENE` / `DART3D_MODEL` defines: a model
  /// boots the explorer with that item; an unknown or empty scene
  /// boots the home tab.
  AppRoute.boot({String scene = '', String model = ''})
    : _screen = model.isNotEmpty
          ? AppScreen.explorer
          : switch (scene) {
              'dice' => AppScreen.dice,
              'explorer' || 'showcase' || 'gallery' => AppScreen.explorer,
              _ => AppScreen.home,
            };

  AppScreen _screen;

  /// The active screen.
  AppScreen get screen => _screen;

  /// The active tab index (`0..2`).
  int get tabIndex => _screen.index;

  /// Switches directly to [next].
  bool select(AppScreen next) {
    _screen = next;
    return true;
  }

  /// Switches to the tab at [index], returning false if out of range.
  bool selectIndex(int index) {
    if (index < 0 || index >= AppScreen.values.length) return false;
    _screen = AppScreen.values[index];
    return true;
  }
}
