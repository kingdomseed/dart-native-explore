/// dart3d's vendored scene-document model (`.fscene` format 6, right-handed
/// world space matching `flutter_scene` 0.25 / `scene` 0.5.0).
///
/// Vendored from `bdero/flutter_scene` (`packages/scene`, MIT) with
/// `package:archive` replaced by `dart:io` `gzip` so `dart3d` has zero
/// `package:archive` dependency and requires no `dependency_overrides` in
/// consumer apps on DartNative.
library;

export 'scene/binary/fsceneb.dart' show kFscenebVersion, writeFsceneb;
export 'scene/compose/compose.dart';
export 'scene/diff.dart';
export 'scene/id.dart';
export 'scene/json/canonical.dart';
export 'scene/json/fscene_json.dart';
export 'scene/json/jsonc.dart';
export 'scene/json/property_json.dart';
export 'scene/log.dart';
export 'scene/mesh_grid_split.dart';
export 'scene/physics/sim_types.dart' show CharacterMovement;
export 'scene/property_value.dart';
export 'scene/scene_document.dart';
export 'scene/specs.dart';
