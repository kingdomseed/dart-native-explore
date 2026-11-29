// The app shell's 3-tab routing (`app_route.dart`): boot defines and
// direct switching between Home, Dice, and Explorer.

import 'package:dart3d_example/app_route.dart';
import 'package:test/test.dart';

void main() {
  group('boot', () {
    test('empty, home, hero, or unknown scene boots home', () {
      expect(AppRoute.boot().screen, AppScreen.home);
      expect(AppRoute.boot(scene: 'home').screen, AppScreen.home);
      expect(AppRoute.boot(scene: 'hero').screen, AppScreen.home);
      expect(AppRoute.boot(scene: 'bogus').screen, AppScreen.home);
      expect(AppRoute.boot().tabIndex, 0);
    });

    test('DART3D_SCENE picks the active tab', () {
      expect(AppRoute.boot(scene: 'dice').screen, AppScreen.dice);
      expect(AppRoute.boot(scene: 'dice').tabIndex, 1);
      expect(AppRoute.boot(scene: 'explorer').screen, AppScreen.explorer);
      expect(AppRoute.boot(scene: 'showcase').screen, AppScreen.explorer);
      expect(AppRoute.boot(scene: 'gallery').screen, AppScreen.explorer);
      expect(AppRoute.boot(scene: 'explorer').tabIndex, 2);
    });

    test('DART3D_MODEL boots explorer regardless of scene', () {
      expect(
        AppRoute.boot(scene: 'dice', model: 'dash').screen,
        AppScreen.explorer,
      );
    });
  });

  group('tab selection', () {
    test('select switches freely between all three tabs', () {
      final route = AppRoute.boot();
      expect(route.select(AppScreen.dice), isTrue);
      expect(route.screen, AppScreen.dice);
      expect(route.select(AppScreen.explorer), isTrue);
      expect(route.screen, AppScreen.explorer);
      expect(route.select(AppScreen.home), isTrue);
      expect(route.screen, AppScreen.home);
    });

    test('selectIndex validates bounds and updates tabIndex', () {
      final route = AppRoute.boot();
      expect(route.selectIndex(1), isTrue);
      expect(route.screen, AppScreen.dice);
      expect(route.tabIndex, 1);
      expect(route.selectIndex(2), isTrue);
      expect(route.screen, AppScreen.explorer);
      expect(route.selectIndex(-1), isFalse);
      expect(route.selectIndex(3), isFalse);
      expect(route.screen, AppScreen.explorer);
    });
  });
}
