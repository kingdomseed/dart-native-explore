## 0.1.0

- First release of `dart3d` for DartNative on iOS (SceneKit on Metal) and Android (Filament 1.77.3 on Vulkan or OpenGL ES 3.2 with Jolt Physics over JNI).
- Adopts the right-handed `.fscene` format-6 document model (`+X` right, `+Y` up, `+Z` toward viewer, `-Z` forward) with vendored `package:scene 0.5.0` types, `.fsceneb` binary decoding (`readFsceneb`), and runtime `.glb`/`.gltf` import (`loadGlb`, `loadGltf`).
- Adds `SceneView`, `SceneController`, structural diffs (`addNode`, `updateNode`, `removeNode`, `upsertResource`, `upsertPayload`, `updateStage`, `updateViews`), `SceneQuality`, `Dart3d.setAndroidBackend`, and cross-platform surface debug views (`SceneDebugView.none`, `normals`, `uv`, `depth`, `wireframe`).
- Supports PBR materials with KHR extensions, procedural and payload geometry, instancing (`d3:instances`), skeletal skinning, morph targets, animation playback, rigid bodies, colliders, joints, character controllers, render-geometry raycasting (`raycastDocument`), camera controllers, render textures, split views, physical/gradient skies with IBL, post-processing effects, particles, trails, and LOD.
- Ships a 3-tab example app (**Home**, **Dice**, **Explorer**) including a 3D physics dice table wired to `mythic_dice_parser`.
