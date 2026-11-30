# dart3d

> Community 3D scene plugin for [DartNative](https://dartnative.com). Not affiliated with or endorsed by Presence Network or DartNative.

`dart3d` renders right-handed `.fscene` format-6 scene documents in DartNative apps using native 3D stacks on each platform.

- **iOS.** SceneKit on Metal (minimum iOS 15.0).
- **Android.** Filament 1.77.3 on Vulkan or OpenGL ES 3.2 with Jolt Physics over JNI (minimum Android API 26).

Scene documents, resources, and runtime commands travel from Dart to native code as `PluginMutation` bytes with zero Flutter method channels.

## Quick start

1. Add `dart3d` to your app's `pubspec.yaml` and run `dn pub get`.

```yaml
dependencies:
	dartnative: ^1.0.0
	dart3d: ^0.1.0
	vector_math: ^2.1.4
```

2. Register plugins in `main()` before calling `runApp`. Optional Android backend selection must run before the first `SceneView` mounts.

```dart
import 'package:dart3d/dart3d.dart';
import 'package:dartnative/dartnative.dart';
import 'package:vector_math/vector_math.dart';

import 'dartnative_plugin_registrant.dart';

void main() {
	DartNativePluginRegistrant.registerAll();
	Dart3d.setAndroidBackend(AndroidBackend.auto);
	runApp(const MyApp());
}
```

3. Mount `SceneView` inside a sized parent and load a `SceneDocument` through `SceneController`.

```dart
class MyApp extends StatefulWidget {
	const MyApp({super.key});

	@override
	State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
	final _controller = SceneController();

	@override
	void initState() {
		super.initState();
		final doc = SceneDocument();
		final geo = doc.addResource(
			GeometryResource(
				doc.newId(),
				procedural: CuboidGeometrySpec(extents: Vector3.all(1.2)),
			),
		);
		final mat = doc.addResource(
			MaterialResource(
				doc.newId(),
				type: 'pbr',
				properties: {
					'baseColor': const ColorValue(0.25, 0.72, 0.95, 1.0),
					'roughness': const DoubleValue(0.35),
					'metallic': const DoubleValue(0.15),
				},
			),
		);
		doc.createNode(
			name: 'cube',
			transform: TrsTransform(rotation: Quaternion.euler(0.35, 0.55, 0)),
			components: [
				ComponentSpec(
					'mesh',
					properties: {
						'geometry': ResourceRefValue(geo.id),
						'material': ResourceRefValue(mat.id),
					},
				),
			],
			root: true,
		);
		doc.createNode(
			name: 'sun',
			transform: TrsTransform(rotation: Quaternion.euler(-0.6, 0.5, 0)),
			components: [
				ComponentSpec(
					'directionalLight',
					properties: {
						'intensity': const DoubleValue(3.0),
						'castsShadow': const BoolValue(true),
					},
				),
			],
			root: true,
		);
		doc.createNode(
			name: 'camera',
			transform: TrsTransform(
				translation: Vector3(0, 1.4, 4.0),
				rotation: Quaternion.euler(0, -0.34, 0),
			),
			components: [
				ComponentSpec(
					'camera',
					properties: {'fovY': const DoubleValue(0.85)},
				),
			],
			root: true,
		);
		_controller.loadDocument(doc);
	}

	@override
	void dispose() {
		_controller.dispose();
		super.dispose();
	}

	@override
	Widget build(BuildContext context) {
		return Scaffold(
			body: SizedBox.expand(
				child: SceneView(
					controller: _controller,
					backgroundColor: 0xFF0B1016,
				),
			),
		);
	}
}
```

## Coordinate system and formats

`dart3d` uses the `flutter_scene` 0.25 right-handed world convention.

- `+X` points right.
- `+Y` points up.
- `+Z` points toward the viewer.
- `-Z` points forward.

Supported scene inputs:

- `.fscene` format-6 JSON via `readFscene`, `readFsceneWithExtensions`, or `controller.loadFscene`.
- `.fsceneb` binary containers (`FSCB` header with `JSON`, `BLOB`, and `GZBL` chunks) via `readFsceneb`.
- Runtime `.glb` and `.gltf` import via `controller.loadGlb` and `controller.loadGltf`.

## Runtime capabilities

- **Scene graph and diffs.** Full loads (`loadDocument`, `loadDocumentComposed`) plus incremental ops (`addNode`, `updateNode`, `removeNode`, `upsertResource`, `upsertPayload`, `updateStage`, `updateViews`, `serializeScene`, lazy prefab streaming).
- **Rendering and lighting.** PBR materials with KHR extensions, directional, point, spot, and rect-area lights, shadow maps with per-node `shadowCastingMode` and `renderOrder`, physical and gradient skies with IBL, perspective and 6-mode orthographic cameras, render textures, split views, and post-processing effects (bloom, AO, fog, DoF, color grading, TAA).
- **Geometry and animation.** Procedural primitives (`d3:procMesh`), payload vertex/index buffers, instancing (`d3:instances`), multi-primitive meshes, skeletal skinning, morph targets, animation playback, trails, LOD, and sprite or mesh particles.
- **Physics and interaction.** Rigid bodies, colliders (`box`, `sphere`, `capsule`, `cylinder`, `convexHull`, `triMesh`, `concaveMesh`, `heightField`, `compound`), joints, character controllers, physics events and queries, pure-Dart render-geometry raycasting (`raycastDocument`), and camera controllers (`OrbitCameraController`, `FlyCameraController`).
- **Diagnostics.** Cross-platform surface debug views via `controller.setDebugView(SceneDebugView.normals | uv | depth | wireframe | none)` and per-view statistics (`SceneView(showsStatistics: true)`).

## Android backend and quality tiers

- Call `Dart3d.setAndroidBackend(AndroidBackend.auto | opengl | vulkan)` before mounting any `SceneView`.
- `AndroidBackend.auto` selects Vulkan on standard-tier GPUs and OpenGL on entry-level GPUs (for example Mali-G52 or Mali-G57) or devices under 3 GB of RAM.
- Pass `SceneQuality.low`, `SceneQuality.medium`, or `SceneQuality.high` to `SceneView(quality: ...)` to override the automatic pipeline preset.
- Android ships precompiled Filament material packages for the fixed material set (lit, unlit, trail, shadow catcher, particles, sprites) for both OpenGL and Vulkan. KHR extension variants and the surface debug shader compile on first use and cache on device.

## Platform notes

- **iOS SceneKit limits.** `meshParticleEmitter` renders as a material-tinted sprite pass, and SceneKit skips directional cascades, contact shadows, SSR, GI, god rays, specular, anisotropy, IOR, volume, and dispersion lobes. KTX2 decoding supports non-supercompressed KTX2 textures.
- **Android Filament limits.** Chromatic aberration, GI, god rays, and auto-exposure metering are skipped. Contact events report one point per manifold.
- **Instancing.** `d3:instances` bakes transforms into a single mesh capped by `kD3MaxBakedVertices` (`1 << 20`) and `kD3MaxBakedInstances`.

## Example app

The `example/` directory holds a 3-tab DartNative app you can run with `dn run --release -d <device-id>`:

- **Home.** Spinning 3D DartNative logo with bloom and quick navigation.
- **Dice.** Interactive 3D physics dice table wired to `mythic_dice_parser` (`4d6-L`, `2d20-L`, `1d20+5`, `1d%`, custom expressions, roll history).
- **Explorer.** Scene browser covering models, physics, lighting, 0.25 orthographic cameras, shadow casting modes, render order, and live surface debug views.

## Bundled agent skill

AI coding agents can load `skills/dart3d/SKILL.md` for concise API usage, coordinate conventions, and integration rules.
