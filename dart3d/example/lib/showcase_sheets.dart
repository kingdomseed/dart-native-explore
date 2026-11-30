import 'package:dart3d/dart3d.dart';
import 'package:dartnative/dartnative.dart';

import 'showcase_loader.dart';

void showShowcaseScenePickerSheet({
  required BuildContext context,
  required List<ShowcaseItem> items,
  required int selectedIndex,
  required void Function(int index) onSelect,
}) {
  final grouped = <String, List<(int, ShowcaseItem)>>{};
  for (var i = 0; i < items.length; i++) {
    final it = items[i];
    grouped.putIfAbsent(it.category, () => []).add((i, it));
  }
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: const Color(0xFF11161C),
    builder: (sheetContext) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '3D Scenes',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Color(0xFFEFF2F5),
              ),
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final entry in grouped.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 6),
                        child: Text(
                          entry.key.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                            color: Color(0xFF8B949E),
                          ),
                        ),
                      ),
                      for (final (idx, item) in entry.value)
                        GestureDetector(
                          onTap: () {
                            Navigator.pop(sheetContext);
                            onSelect(idx);
                          },
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: idx == selectedIndex
                                  ? const Color(0x28A1EA5A)
                                  : const Color(0xFF1A222B),
                              borderRadius: BorderRadius.circular(12),
                              border: idx == selectedIndex
                                  ? Border.all(
                                      color: const Color(0x88A1EA5A),
                                    )
                                  : null,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.displayTitle,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: idx == selectedIndex
                                              ? const Color(0xFFA1EA5A)
                                              : const Color(0xFFEFF2F5),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        item.note,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF8B949E),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (idx == selectedIndex) ...[
                                  const SizedBox(width: 8),
                                  const Icon(
                                    CupertinoIcons.checkmark,
                                    size: 16,
                                    color: Color(0xFFA1EA5A),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

void showShowcaseOptionsSheet({
  required BuildContext context,
  required SceneQuality? quality,
  required bool showStats,
  required SceneDebugView debugView,
  required void Function(SceneQuality? quality) onSelectQuality,
  required VoidCallback onToggleStats,
  required void Function(SceneDebugView mode) onSelectDebugView,
  String? u1ActionLabel,
  VoidCallback? onCycleU1,
  String? w17ActionLabel,
  VoidCallback? onCycleW17,
  String? animActionLabel,
  VoidCallback? onCycleAnim,
}) {
  final hasSceneActions =
      u1ActionLabel != null ||
      w17ActionLabel != null ||
      animActionLabel != null;
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: const Color(0xFF11161C),
    builder: (sheetContext) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Renderer Options',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Color(0xFFEFF2F5),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'QUALITY TIER',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: Color(0xFF8B949E),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final tier in <(String, SceneQuality?)>[
                  ('Auto', null),
                  ('Low', SceneQuality.low),
                  ('Med', SceneQuality.medium),
                  ('High', SceneQuality.high),
                ])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: GestureDetector(
                        onTap: () {
                          onSelectQuality(tier.$2);
                          Navigator.pop(sheetContext);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: quality == tier.$2
                                ? const Color(0x33A1EA5A)
                                : const Color(0xFF1A222B),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Center(
                            child: Text(
                              tier.$1,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: quality == tier.$2
                                    ? const Color(0xFFA1EA5A)
                                    : const Color(0xFFEFF2F5),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Performance Stats HUD',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFFEFF2F5),
                    ),
                  ),
                ),
                Button(
                  onPressed: () {
                    onToggleStats();
                    Navigator.pop(sheetContext);
                  },
                  shape: const StadiumBorder(),
                  color: showStats
                      ? const Color(0xFFA1EA5A)
                      : const Color(0xFF26303B),
                  foregroundColor: showStats
                      ? const Color(0xFF121F05)
                      : const Color(0xFFEFF2F5),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Text(showStats ? 'On' : 'Off'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'SURFACE DEBUG VIEW',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: Color(0xFF8B949E),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final entry in <(String, SceneDebugView)>[
                  ('Off', SceneDebugView.none),
                  ('Normals', SceneDebugView.normals),
                  ('UV', SceneDebugView.uv),
                  ('Depth', SceneDebugView.depth),
                  ('Wireframe', SceneDebugView.wireframe),
                ])
                  GestureDetector(
                    onTap: () {
                      onSelectDebugView(entry.$2);
                      Navigator.pop(sheetContext);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: debugView == entry.$2
                            ? const Color(0x33A1EA5A)
                            : const Color(0xFF1A222B),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        entry.$1,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: debugView == entry.$2
                              ? const Color(0xFFA1EA5A)
                              : const Color(0xFFEFF2F5),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (hasSceneActions) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  if (u1ActionLabel != null && onCycleU1 != null)
                    Expanded(
                      child: Button(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          onCycleU1();
                        },
                        shape: const StadiumBorder(),
                        color: const Color(0xFF1A222B),
                        foregroundColor: const Color(0xFFEFF2F5),
                        fontSize: 13,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(u1ActionLabel),
                      ),
                    ),
                  if (w17ActionLabel != null && onCycleW17 != null)
                    Expanded(
                      child: Button(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          onCycleW17();
                        },
                        shape: const StadiumBorder(),
                        color: const Color(0xFF1A222B),
                        foregroundColor: const Color(0xFFEFF2F5),
                        fontSize: 13,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(w17ActionLabel),
                      ),
                    ),
                  if (animActionLabel != null && onCycleAnim != null)
                    Expanded(
                      child: Button(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          onCycleAnim();
                        },
                        shape: const StadiumBorder(),
                        color: const Color(0xFF1A222B),
                        foregroundColor: const Color(0xFFEFF2F5),
                        fontSize: 13,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(animActionLabel),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      );
    },
  );
}
