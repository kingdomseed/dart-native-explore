---
name: dart3d
description: Build 3D scenes, physics, lighting, and interactive models in DartNative apps with the dart3d plugin (SceneKit on iOS, Filament + Jolt on Android). Use when adding 3D views, loading .fscene/.fsceneb/.glb assets, wiring cameras or raycasting, or debugging dart3d rendering.
---

# dart3d

Use `dart3d` to render right-handed `.fscene` format-6 3D scenes inside DartNative iOS and Android apps.

## Setup rules

1. Add `dart3d` to `pubspec.yaml` and run `dn pub get` so `lib/dartnative_plugin_registrant.dart` regenerates with `Dart3dFFIBindings.loadSymbols()`.
2. Call `DartNativePluginRegistrant.registerAll()` in `main()` before `runApp(...)`. Do not call `Dart3dFFIBindings.loadSymbols()` manually.
3. If selecting an Android Filament backend, call `Dart3d.setAndroidBackend(AndroidBackend.auto | opengl | vulkan)` in `main()` before mounting any `SceneView`.
4. Always mount `SceneView` inside a parent with a definite size (`SizedBox.expand`, `Expanded`, or `Positioned.fill`). Mount one active `SceneView` per screen on Android to avoid overlapping `SurfaceView` layers.

## Coordinate system

`dart3d` matches `flutter_scene` 0.25 right-handed world space.

- `+X` right, `+Y` up, `+Z` toward viewer, `-Z` forward.
- Place cameras at positive `Z` (for example `Vector3(0, 1.5, 4.0)`) looking toward `-Z` (`Quaternion.euler(-0.3, 0, 0)` or `OrbitCameraController`).

## Core API surface (`package:dart3d/dart3d.dart`)

- **Widget:** `SceneView(controller:, backgroundColor:, quality:, allowsCameraControl:, showsStatistics:)`.
- **Controller:** `SceneController` owns the scene lifecycle.
  - Full load: `loadDocument(doc)`, `loadDocumentComposed(doc)`, `loadFscene(jsonString)`, `loadGlb(bytes)`, `loadGltf(json, ...)`.
  - Incremental updates: `addNode`, `updateNode`, `removeNode`, `upsertResource`, `upsertPayload`, `updateStage`, `updateViews`, `setNodeTransforms`.
  - Animation: `playAnimation`, `pauseAnimation`, `stopAnimation`, `setMorphWeights`.
  - Physics: `setBodyVelocity`, `applyImpulse`, `raycast`, `shapecast`, `overlap`, `moveCharacter`, `addJoint`, `updateJoint`, `removeJoint`.
  - Debug views: `setDebugView(SceneDebugView.none | normals | uv | depth | wireframe)`.
  - Always call `controller.dispose()` in `State.dispose()`.
- **Binary scenes:** `readFsceneb(Uint8List bytes)` decodes `.fsceneb` files into a `SceneDocument`.
- **Pure-Dart picking:** `raycastDocument(doc, ray)` and `raycastDocumentAll(doc, ray)` test render geometry without a native round-trip.
- **Camera controllers:** `OrbitCameraController` and `FlyCameraController` drive a `SceneCamera` and sync transforms into `SceneController`.

## Common pitfalls

- **White or blank view.** Verify `DartNativePluginRegistrant.registerAll()` ran before `runApp`, `SceneView` has non-zero layout bounds, and the document has at least one `camera` node and one light (or sky IBL).
- **Android release vs debug.** On Android, test with `dn run --release -d <serial>` when verifying shaders, shadows, or performance.
- **Particle gate toggles.** Updating only `paused` or `enabled` on a `particleEmitter` or `meshParticleEmitter` via `updateNode` mutates the live emitter in place without clearing active particles.
- **Disposing controllers.** Dispose the previous `SceneController` when navigating away so native Filament/SceneKit views release GPU memory cleanly.
