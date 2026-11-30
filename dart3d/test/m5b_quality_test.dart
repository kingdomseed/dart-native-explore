// Unit tests for Milestone 5B:
// - #61 OrbitCameraController direct azimuth/elevation setter sync
// - #61 Persistent ProceduralGeometry BVH caching & d3BakedInstanceCount raycast cap
// - #61 Polyline dashes/widths + tagged points in extension resources
// - V6e SceneDebugView enum values
import 'package:dart3d/src/camera.dart';
import 'package:dart3d/src/camera_controllers.dart';
import 'package:dart3d/src/geometry/proc.dart';
import 'package:dart3d/src/raycast.dart';
import 'package:dart3d/src/scene_controller.dart';
import 'package:dart3d/src/scene_model.dart';
import 'package:test/test.dart';
import 'package:vector_math/vector_math.dart';

void main() {
  group('Issue #61: OrbitCameraController direct setter sync', () {
    test('mutating azimuth and elevation directly syncs damping target and camera', () {
      final cam = SceneCamera.perspective();
      final ctrl = OrbitCameraController(
        camera: cam,
        target: Vector3.zero(),
        distance: 5.0,
        azimuth: 0.0,
        elevation: 0.2,
        damping: 0.85,
      );

      ctrl.azimuth = 1.25;
      ctrl.elevation = 0.75;
      final posAfterSet = cam.position.clone();

      // With damping enabled, calling update() must NOT drift back toward the
      // old desired angles (0.0, 0.2) — setters synced _desiredAzimuth/Elevation.
      ctrl.update(1 / 60);
      expect(ctrl.azimuth, closeTo(1.25, 1e-6));
      expect(ctrl.elevation, closeTo(0.75, 1e-6));
      expect((cam.position - posAfterSet).length, lessThan(1e-6));
    });

    test('elevation setter clamps to [minElevation, maxElevation]', () {
      final ctrl = OrbitCameraController(
        minElevation: -0.5,
        maxElevation: 0.5,
      );
      ctrl.elevation = 2.0;
      expect(ctrl.elevation, closeTo(0.5, 1e-6));
      ctrl.elevation = -2.0;
      expect(ctrl.elevation, closeTo(-0.5, 1e-6));
    });
  });

  group('Issue #61: raycast procedural BVH cache & instance vertex budget', () {
    test('repeated raycasts against a procedural sphere hit accurately', () {
      final doc = SceneDocument();
      final geo = doc
          .addResource(
            GeometryResource(
              doc.newId(),
              procedural: SphereGeometrySpec(radius: 1.0, segments: 16, rings: 12),
            ),
          )
          .id;
      final node = doc.createNode(
        name: 'ball',
        components: [
          ComponentSpec('mesh', properties: {'geometry': ResourceRefValue(geo)}),
        ],
        root: true,
      );

      final ray = Ray.originDirection(Vector3(0, 0, 5), Vector3(0, 0, -1));
      final hit1 = raycastDocument(doc, ray);
      final hit2 = raycastDocument(doc, ray);
      expect(hit1, isNotNull);
      expect(hit2, isNotNull);
      expect(hit1!.node, node.id);
      expect(hit2!.node, node.id);
      expect(hit1.distance, closeTo(4.0, 0.05));
    });

    test('d3BakedInstanceCount caps huge instance lists consistently', () {
      // Under the 1<<20 vertex budget, half-budget meshes allow 2 instances
      // and over-budget meshes keep a single instance (0 requested -> 0).
      expect(d3BakedInstanceCount(10, 1 << 19), 2);
      expect(d3BakedInstanceCount(10, (1 << 20) + 1), 1);
      expect(d3BakedInstanceCount(0, 100), 0);
    });

    test('polyline raycast forwards dashes/widths without error', () {
      final doc = SceneDocument();
      doc.createNode(
        name: 'dashedLine',
        components: [
          ComponentSpec(
            kD3ProcMeshType,
            properties: {
              'shape': const StringValue('polyline'),
              'points': ListValue([
                Vec3Value(Vector3(-2, 0, 0)),
                Vec3Value(Vector3(2, 0, 0)),
              ]),
              'width': const DoubleValue(0.4),
              'widths': ListValue([
                const DoubleValue(0.4),
                const DoubleValue(0.4),
              ]),
              'dashes': ListValue([
                const DoubleValue(1.0),
                const DoubleValue(0.5),
              ]),
            },
          ),
        ],
        root: true,
      );
      final ray = Ray.originDirection(Vector3(-1.5, 0, 5), Vector3(0, 0, -1));
      final hit = raycastDocument(doc, ray);
      expect(hit, isNotNull);
    });
  });

  group('V6e: SceneDebugView enum', () {
    test('exposes all five cross-platform surface debug modes', () {
      expect(
        SceneDebugView.values.map((v) => v.name),
        ['none', 'normals', 'uv', 'depth', 'wireframe'],
      );
    });
  });
}
