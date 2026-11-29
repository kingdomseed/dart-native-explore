import 'dart:convert';
import 'dart:typed_data';

import 'package:dart3d/dart3d.dart';
import 'package:dart3d/src/gltf/coordinate_policy.dart';
import 'package:test/test.dart';
import 'package:vector_math/vector_math.dart';

void main() {
  group('flutter_scene 0.25 / .fscene format 6 RH migration', () {
    test('writeFscene emits format 6 and round-trips cleanly', () {
      final doc = SceneDocument();
      final camId = doc.newId();
      doc.addNode(
        NodeSpec(
          id: camId,
          transform: lookAtTransform(Vector3(0, 2, 6), Vector3.zero()),
          components: [
            ComponentSpec(
              'camera',
              properties: {'projection': const StringValue('perspective')},
            ),
          ],
        ),
      );
      doc.roots.add(camId);

      final text = writeFscene(doc);
      final json = jsonDecode(text) as Map<String, Object?>;
      expect(json['fscene'], currentFsceneVersion);
      expect(currentFsceneVersion, 6);

      final decoded = readFscene(text);
      expect(decoded.nodes[camId], isNotNull);
      final cam = SceneCamera.fromDocument(decoded)!;
      expect(cam.position.z, closeTo(6.0, 1e-5));
      expect((cam.target - cam.position).normalized().z, lessThan(0.0));
    });

    test(
      'v5 document migrates to format 6 with legacyLeftHanded and environmentMirrorZ',
      () {
        final docId = DocumentId(Uint8List(16)).toToken();
        final helper = SceneDocument();
        final geoTok = 'geo:${helper.newId().toToken()}';
        final envTok = 'env:${helper.newId().toToken()}';
        final nodeTok = 'n:${helper.newId().toToken()}';
        final skinTok = 'skin:${helper.newId().toToken()}';
        final animTok = 'anim:${helper.newId().toToken()}';
        final vtxTok = 'chunk:${helper.newId().toToken()}';
        final ibmTok = 'chunk:${helper.newId().toToken()}';
        final tlTok = 'chunk:${helper.newId().toToken()}';
        final kfTok = 'chunk:${helper.newId().toToken()}';
        final v5Json = <String, Object?>{
          'fscene': 5,
          'documentId': docId,
          'stage': <String, Object?>{'environment': envTok},
          'payloads': <String, Object?>{
            vtxTok: {
              'encoding': 'vertexBuffer',
              'layout': 'unskinned',
            },
            ibmTok: {'encoding': 'matrices'},
            tlTok: {'encoding': 'floats'},
            kfTok: {'encoding': 'floats'},
          },
          'resources': <String, Object?>{
            geoTok: {
              'kind': 'geometry',
              'vertices': vtxTok,
              'bounds': {
                'min': [-1.0, -2.0, 3.0],
                'max': [1.0, 2.0, 5.0],
              },
            },
            envTok: {
              'kind': 'environment',
              'source': 'sky.hdr',
            },
          },
          'nodes': <String, Object?>{
            nodeTok: {
              'transform': {
                'trs': {
                  't': [1.0, 2.0, 3.0],
                  'r': [0.0, 0.0, 0.0, 1.0],
                  's': [1.0, 1.0, 1.0],
                },
              },
            },
          },
          'roots': [nodeTok],
          'skins': <String, Object?>{
            skinTok: {
              'joints': [nodeTok],
              'inverseBindMatrices': ibmTok,
            },
          },
          'animations': <String, Object?>{
            animTok: {
              'name': 'walk',
              'channels': [
                {
                  'target': nodeTok,
                  'property': 'translation',
                  'timeline': tlTok,
                  'keyframes': kfTok,
                },
              ],
            },
          },
        };

        final doc = readFscene(jsonEncode(v5Json));
        final geo = doc.resources.values.whereType<GeometryResource>().single;
        expect(geo.legacyLeftHanded, isTrue);
        // Bounds Z reflected and swapped: [3, 5] -> [-5, -3]
        expect(geo.bounds!.min.z, closeTo(-5.0, 1e-5));
        expect(geo.bounds!.max.z, closeTo(-3.0, 1e-5));

        final env = doc.resources.values
            .whereType<EnvironmentResource>()
            .single;
        expect(env.environmentMirrorZ, isTrue);

        final node = doc.nodes.values.single;
        final t = (node.transform as TrsTransform).translation;
        expect(t.x, closeTo(1.0, 1e-5));
        expect(t.y, closeTo(2.0, 1e-5));
        expect(t.z, closeTo(-3.0, 1e-5));

        expect(doc.skins.values.single.legacyLeftHanded, isTrue);
        expect(doc.animations.values.single.legacyLeftHanded, isTrue);
      },
    );

    test('writeFsceneb and readFsceneb round-trip via dart:io gzip', () {
      final doc = SceneDocument();
      final chunkId = doc.newId();
      final bytes = Uint8List.fromList(
        List<int>.generate(256, (i) => i & 0xff),
      );
      doc.addPayload(
        PayloadSpec(chunkId, encoding: PayloadEncoding.floats, bytes: bytes),
      );
      final nodeId = doc.newId();
      doc.addNode(
        NodeSpec(
          id: nodeId,
          name: 'rh_node',
          transform: TrsTransform(translation: Vector3(1, 2, -3)),
        ),
      );
      doc.roots.add(nodeId);

      final container = writeFsceneb(doc);
      final decoded = readFsceneb(container);
      expect(decoded.nodes[nodeId]?.name, 'rh_node');
      expect(
        (decoded.nodes[nodeId]!.transform as TrsTransform).translation.z,
        closeTo(-3.0, 1e-5),
      );
      expect(decoded.payload(chunkId)?.bytes, orderedEquals(bytes));
    });

    test('diffCommands preserves legacyLeftHanded on skins and animations', () {
      final empty = SceneDocument();
      final doc = SceneDocument();
      final jointId = doc.newId();
      final ibmId = doc.newId();
      final tlId = doc.newId();
      final kfId = doc.newId();
      final skinId = doc.newId();
      final animId = doc.newId();
      doc.addNode(NodeSpec(id: jointId));
      doc.roots.add(jointId);
      doc.addPayload(
        PayloadSpec(
          ibmId,
          encoding: PayloadEncoding.matrices,
          bytes: Uint8List(64),
        ),
      );
      doc.addPayload(
        PayloadSpec(tlId, encoding: PayloadEncoding.floats, bytes: Uint8List(4)),
      );
      doc.addPayload(
        PayloadSpec(kfId, encoding: PayloadEncoding.floats, bytes: Uint8List(12)),
      );
      doc.addSkin(
        SkinSpec(
          skinId,
          joints: [jointId],
          inverseBindMatrices: ibmId,
          legacyLeftHanded: true,
        ),
      );
      doc.addAnimation(
        AnimationSpec(
          animId,
          name: 'legacy',
          legacyLeftHanded: true,
          channels: [
            AnimationChannelSpec(
              target: jointId,
              property: AnimationProperty.translation,
              timeline: tlId,
              keyframes: kfId,
            ),
          ],
        ),
      );

      final ops = diffCommands(diffScene(empty, doc), empty, doc);
      final skinOp = ops.singleWhere((o) => o['op'] == 'upsertSkin');
      expect((skinOp['skin'] as Map)['legacyLeftHanded'], isTrue);
      final animOp = ops.singleWhere((o) => o['op'] == 'upsertAnimation');
      expect((animOp['animation'] as Map)['legacyLeftHanded'], isTrue);
    });

    test('glTF coordinate policy is natively RH (no Z-bake)', () {
      const policy = GltfCoordinatePolicy.bakeNative;
      expect(policy.bakesNative, isFalse);
      final v = Vector3(1, 2, 3);
      expect(policy.convertPosition(v), equals(v));
      final q = Quaternion(0.1, 0.2, 0.3, 0.9273618);
      expect(policy.convertRotation(q), equals(q));
    });
  });
}
