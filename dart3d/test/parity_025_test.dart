// Unit tests for Milestone 5A `flutter_scene 0.25` wire & rendering parity:
// - `diffScene` + `diffCommands` emit `shadowCasting` and `renderOrder`
// - `writeFscene` / `readFscene` round-trip 0.25 ortho camera & point-light shadow keys
// - glTF import emits sampler wrapS/wrapT and applies `-split<N>` mesh split hints
import 'dart:convert';
import 'dart:typed_data';

import 'package:dart3d/src/diff_apply.dart';
import 'package:dart3d/src/glb_import.dart';
import 'package:dart3d/src/scene_model.dart';
import 'package:test/test.dart';
import 'package:vector_math/vector_math.dart';

void main() {
  group('NodeSpec.shadowCastingMode and renderOrder diffs', () {
    test('addNode and updateNode encode shadowCasting and renderOrder', () {
      final docA = SceneDocument();
      final node = docA.createNode(name: 'pillar', root: true)
        ..shadowCastingMode = 'on'
        ..renderOrder = 0;

      final docB = SceneDocument();
      docB.addNode(
        NodeSpec(
          id: node.id,
          name: 'pillar',
          shadowCastingMode: 'shadowsOnly',
          renderOrder: 3.0,
        ),
        root: true,
      );

      final diff = diffScene(docA, docB);
      expect(diff.changed, hasLength(1));
      expect(diff.changed.single.shadowCasting, isTrue);
      expect(diff.changed.single.renderOrder, isTrue);

      final ops = diffCommands(diff, docA, docB);
      final update = ops.firstWhere((o) => o['op'] == 'updateNode');
      expect(update['flags'], containsAll(['shadowCasting', 'renderOrder']));
      final spec = update['spec'] as Map<String, Object?>;
      expect(spec['shadowCasting'], 'shadowsOnly');
      expect(spec['renderOrder'], 3.0);

      // Fresh addNode also encodes off-default fields.
      final freshDiff = diffScene(SceneDocument(), docB);
      final freshOps = diffCommands(freshDiff, SceneDocument(), docB);
      final add = freshOps.firstWhere((o) => o['op'] == 'addNode');
      final addSpec = add['spec'] as Map<String, Object?>;
      expect(addSpec['shadowCasting'], 'shadowsOnly');
      expect(addSpec['renderOrder'], 3.0);
    });
  });

  group('0.25 ortho camera and point-light shadow round-trip', () {
    test('writeFscene / readFscene preserves 0.25 ortho and point shadow keys', () {
      final doc = SceneDocument();
      doc.createNode(
        name: 'cam',
        components: [
          ComponentSpec(
            'camera',
            properties: {
              'projection': const StringValue('orthographic'),
              'orthographicSize': const StringValue('contain'),
              'orthographicWidth': const DoubleValue(12.0),
              'orthographicHeight': const DoubleValue(8.0),
              'orthographicNear': const DoubleValue(-15.0),
              'orthographicFar': const DoubleValue(250.0),
              'orthographicZoom': const DoubleValue(1.5),
              'orthographicPixelsPerUnit': const DoubleValue(48.0),
              'orthographicOffset': Vec2Value(Vector2(1.0, -0.5)),
            },
          ),
        ],
        root: true,
      );
      doc.createNode(
        name: 'lamp',
        components: [
          ComponentSpec(
            'pointLight',
            properties: {
              'castsShadow': const BoolValue(true),
              'shadowMapResolution': const DoubleValue(512),
              'shadowSoftness': const DoubleValue(1.25),
              'shadowNear': const DoubleValue(0.2),
              'shadowDepthBias': const DoubleValue(0.01),
              'shadowNormalBias': const DoubleValue(0.05),
              'shadowCasterFaces': const StringValue('back'),
            },
          ),
        ],
        root: true,
      )
        ..shadowCastingMode = 'off'
        ..renderOrder = -2;

      final roundTripped = readFscene(writeFscene(doc));
      final cam = roundTripped.nodes.values.firstWhere((n) => n.name == 'cam');
      final camProps = cam.components.single.properties;
      expect((camProps['projection'] as StringValue).value, 'orthographic');
      expect((camProps['orthographicSize'] as StringValue).value, 'contain');
      expect((camProps['orthographicNear'] as DoubleValue).value, -15.0);
      expect((camProps['orthographicZoom'] as DoubleValue).value, 1.5);

      final lamp = roundTripped.nodes.values.firstWhere(
        (n) => n.name == 'lamp',
      );
      expect(lamp.shadowCastingMode, 'off');
      expect(lamp.renderOrder, -2);
      final lightProps = lamp.components.single.properties;
      expect((lightProps['castsShadow'] as BoolValue).value, isTrue);
      expect((lightProps['shadowMapResolution'] as DoubleValue).value, 512);
      expect((lightProps['shadowCasterFaces'] as StringValue).value, 'back');
    });
  });

  group('glTF sampler wrap modes and -split<N> mesh split hints', () {
    test('importGltfToSceneDocument emits wrapS/wrapT for clamp & mirror', () {
      // Minimal 1-triangle glTF with a single texture using CLAMP_TO_EDGE (33071)
      // on S and MIRRORED_REPEAT (33648) on T.
      final positions = Float32List.fromList([0, 0, 0, 1, 0, 0, 0, 1, 0]);
      final bin = positions.buffer.asUint8List();
      // Minimal valid 1x1 PNG header bytes (base64 data URI).
      final pngBytes = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
      ]);
      final gltf = jsonEncode({
        'asset': {'version': '2.0'},
        'scene': 0,
        'scenes': [
          {'nodes': [0]},
        ],
        'nodes': [
          {'name': 'tri', 'mesh': 0},
        ],
        'meshes': [
          {
            'primitives': [
              {
                'attributes': {'POSITION': 0},
                'material': 0,
              },
            ],
          },
        ],
        'materials': [
          {
            'pbrMetallicRoughness': {
              'baseColorTexture': {'index': 0},
            },
          },
        ],
        'textures': [
          {'sampler': 0, 'source': 0},
        ],
        'samplers': [
          {'wrapS': 33071, 'wrapT': 33648},
        ],
        'images': [
          {'uri': 'tex.png', 'mimeType': 'image/png'},
        ],
        'buffers': [
          {'uri': 'mesh.bin', 'byteLength': bin.length},
        ],
        'bufferViews': [
          {'buffer': 0, 'byteOffset': 0, 'byteLength': bin.length},
        ],
        'accessors': [
          {
            'bufferView': 0,
            'componentType': 5126,
            'count': 3,
            'type': 'VEC3',
            'min': [0.0, 0.0, 0.0],
            'max': [1.0, 1.0, 0.0],
          },
        ],
      });

      final doc = importGltfToSceneDocument(
        Uint8List.fromList(utf8.encode(gltf)),
        resolveUri: (uri) => uri == 'mesh.bin' ? bin : pngBytes,
      );

      final textures = doc.resources.values.whereType<TextureResource>();
      expect(textures, hasLength(1));
      final tex = textures.single;
      expect(tex.unknown['wrapS'], 'clamp');
      expect(tex.unknown['wrapT'], 'mirror');
    });

    test('importGltfToSceneDocument splits mesh on -split2 node hint', () {
      // Two triangles in distinct grid cells (0..1 and 5..6) on a node named `floor-split2`.
      final positions = Float32List.fromList([
        0, 0, 0, 1, 0, 0, 0, 0, 1,
        5, 0, 5, 6, 0, 5, 5, 0, 6,
      ]);
      final bin = positions.buffer.asUint8List();
      final gltf = jsonEncode({
        'asset': {'version': '2.0'},
        'scene': 0,
        'scenes': [
          {'nodes': [0]},
        ],
        'nodes': [
          {'name': 'floor-split2', 'mesh': 0},
        ],
        'meshes': [
          {
            'primitives': [
              {
                'attributes': {'POSITION': 0},
              },
            ],
          },
        ],
        'buffers': [
          {'uri': 'mesh.bin', 'byteLength': bin.length},
        ],
        'bufferViews': [
          {'buffer': 0, 'byteOffset': 0, 'byteLength': bin.length},
        ],
        'accessors': [
          {
            'bufferView': 0,
            'componentType': 5126,
            'count': 6,
            'type': 'VEC3',
            'min': [0.0, 0.0, 0.0],
            'max': [6.0, 0.0, 6.0],
          },
        ],
      });

      final doc = importGltfToSceneDocument(
        Uint8List.fromList(utf8.encode(gltf)),
        resolveUri: (_) => bin,
      );

      // The -split2 hint should replace the single mesh node with split cell children.
      final floor = doc.nodes.values.firstWhere((n) => n.name == 'floor');
      expect(floor.children.length, greaterThanOrEqualTo(2));
    });
  });
}
