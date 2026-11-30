import 'package:dart3d/src/ffi_bindings.dart';
import 'package:test/test.dart';

void main() {
  group('Dart3d.setAndroidBackend', () {
    test('exposes auto, opengl, and vulkan backends', () {
      expect(
        AndroidBackend.values.map((b) => b.name),
        ['auto', 'opengl', 'vulkan'],
      );
    });

    test('is a safe no-op on non-Android hosts', () {
      for (final backend in AndroidBackend.values) {
        expect(() => Dart3d.setAndroidBackend(backend), returnsNormally);
      }
    });
  });
}
