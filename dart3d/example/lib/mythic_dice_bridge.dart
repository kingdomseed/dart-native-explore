/// Pure-Dart bridge between `mythic_dice_parser` and dart3d's physical
/// dice tray (`dice_table_scene.dart`). Kept free of `package:dartnative`
/// imports so it runs under `dn test`.
library;

import 'dart:math';

import 'package:mythic_dice_parser/mythic_dice_parser.dart';

/// Maximum number of physical 3D dice spawned for a single roll term.
/// Larger pools (e.g. `20d6`) fall back seamlessly to RNG so the tray
/// stays readable and fast.
const int kMaxPhysicalDice = 12;

/// Polyhedral die side counts that have a 3D mesh on the obsidian tray
/// (`100` spawns a `d10t` + `d10u` percentile pair).
const Set<int> kSupportedPhysicalSides = {4, 6, 8, 10, 12, 20, 100};

/// Callback invoked when the parser needs physical 3D dice rolled.
/// Receives the ordered list of die kinds (e.g. `['d6', 'd6']` or
/// `['d10t', 'd10u']`) and returns their raw settled top-face values in
/// the exact same order.
typedef PhysicalRollCallback = Future<List<int>> Function(List<String> kinds);

/// Maps a parser roll request (`ndice` × `d<nsides>`) to the physical
/// die kinds to spawn in 3D, or `null` when the request should fall back
/// to RNG (unsupported side count or > [kMaxPhysicalDice] physical dice).
List<String>? physicalDieKindsForRequest({
  required int ndice,
  required int nsides,
}) {
  if (ndice <= 0 || !kSupportedPhysicalSides.contains(nsides)) return null;
  if (nsides == 100) {
    if (ndice * 2 > kMaxPhysicalDice) return null;
    return [
      for (var i = 0; i < ndice; i++) ...const ['d10t', 'd10u'],
    ];
  }
  if (ndice > kMaxPhysicalDice) return null;
  final kind = switch (nsides) {
    4 => 'd4',
    6 => 'd6',
    8 => 'd8',
    10 => 'd10u',
    12 => 'd12',
    20 => 'd20',
    _ => null,
  };
  if (kind == null) return null;
  return List<String>.filled(ndice, kind);
}

/// Converts raw physical top-face values returned by the 3D tray into
/// parser values (`1..nsides`):
/// - `d10u` faces are `0..9`; for a `d10`, `0` reads as `10`.
/// - `d10t` (`0, 10..90`) + `d10u` (`0..9`) combine as percentile `1..100`
///   where `00 + 0 = 100`.
List<int> decodePhysicalFaces({
  required int ndice,
  required int nsides,
  required List<int> rawFaces,
}) {
  if (nsides == 100) {
    if (rawFaces.length < ndice * 2) {
      throw ArgumentError(
        'Expected ${ndice * 2} raw faces for ${ndice}d100, got ${rawFaces.length}',
      );
    }
    return [
      for (var i = 0; i < ndice; i++)
        (() {
          final sum = rawFaces[i * 2] + rawFaces[i * 2 + 1];
          return sum == 0 ? 100 : sum;
        })(),
    ];
  }
  if (rawFaces.length < ndice) {
    throw ArgumentError(
      'Expected $ndice raw faces for ${ndice}d$nsides, got ${rawFaces.length}',
    );
  }
  if (nsides == 10) {
    return [
      for (var i = 0; i < ndice; i++) rawFaces[i] == 0 ? 10 : rawFaces[i],
    ];
  }
  return rawFaces.take(ndice).toList(growable: false);
}

/// A quick-tap preset expression shown in the Mythic Dice HUD.
final class MythicDicePreset {
  const MythicDicePreset({
    required this.label,
    required this.expression,
    required this.subtitle,
  });

  final String label;
  final String expression;
  final String subtitle;
}

/// Curated quick presets using verified `mythic_dice_parser` notation.
const List<MythicDicePreset> kMythicDicePresets = [
  MythicDicePreset(label: 'd20', expression: '1d20', subtitle: 'Single d20'),
  MythicDicePreset(
    label: 'Adv',
    expression: '2d20-L',
    subtitle: '2d20 keep high',
  ),
  MythicDicePreset(
    label: 'Disadv',
    expression: '2d20-H',
    subtitle: '2d20 keep low',
  ),
  MythicDicePreset(
    label: '4d6-L',
    expression: '4d6-L',
    subtitle: 'Ability score',
  ),
  MythicDicePreset(
    label: '2d6+4',
    expression: '2d6+4',
    subtitle: 'Damage + mod',
  ),
  MythicDicePreset(
    label: 'd%',
    expression: '1d%',
    subtitle: 'Percentile 1–100',
  ),
  MythicDicePreset(
    label: 'Attack',
    expression: '"Attack": 1d20+5, "Damage": 2d6+3',
    subtitle: 'Labeled multi-roll',
  ),
];

/// Display model for one die or constant chip in a [MythicRollRecord].
final class MythicDieChip {
  const MythicDieChip({
    required this.valueText,
    required this.dieLabel,
    this.groupLabel,
    this.discarded = false,
    this.critSuccess = false,
    this.critFailure = false,
    this.exploded = false,
    this.success = false,
    this.failure = false,
    this.isModifier = false,
  });

  final String valueText;
  final String dieLabel;
  final String? groupLabel;
  final bool discarded;
  final bool critSuccess;
  final bool critFailure;
  final bool exploded;
  final bool success;
  final bool failure;
  final bool isModifier;
}

/// Completed roll entry evaluated by `mythic_dice_parser`.
final class MythicRollRecord {
  MythicRollRecord({
    required this.expression,
    required this.summary,
    required this.rolledIn3d,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  final String expression;
  final RollSummary summary;
  final bool rolledIn3d;
  final DateTime timestamp;

  int get total => summary.total;

  /// Ordered chips for kept results followed by discarded dice.
  List<MythicDieChip> get chips {
    final out = <MythicDieChip>[];
    for (final die in summary.results) {
      out.add(_chipFor(die, discarded: false));
    }
    for (final die in summary.discarded) {
      out.add(_chipFor(die, discarded: true));
    }
    return out;
  }

  /// Compact one-line summary for history rows and logs.
  String get compactBreakdown {
    final groups = summary.groups;
    if (groups != null && groups.isNotEmpty) {
      return groups.entries
          .map((e) {
            final name = e.key.isEmpty ? 'Roll' : e.key;
            return '$name ${e.value.total}';
          })
          .join(' · ');
    }
    final kept = [
      for (final d in summary.results)
        d.dieType == DieType.singleVal
            ? (d.result >= 0 ? '+${d.result}' : '${d.result}')
            : '${d.result}(${d.getDieGlyph()})',
    ];
    final dropped = [for (final d in summary.discarded) '×${d.result}'];
    final parts = [...kept, ...dropped];
    return parts.isEmpty ? '${summary.total}' : parts.join(' ');
  }

  static MythicDieChip _chipFor(RolledDie die, {required bool discarded}) {
    final isMod = die.dieType == DieType.singleVal && !die.totaled;
    final valueText = isMod && die.result > 0
        ? '+${die.result}'
        : '${die.result}';
    return MythicDieChip(
      valueText: valueText,
      dieLabel: isMod ? 'mod' : die.getDieGlyph(),
      groupLabel: die.groupLabel,
      discarded: discarded || die.discarded,
      critSuccess: die.critSuccess,
      critFailure: die.critFailure,
      exploded: die.exploded || die.explosion,
      success: die.success,
      failure: die.failure,
      isModifier: isMod,
    );
  }
}

/// Evaluates `mythic_dice_parser` expressions by routing supported
/// polyhedral roll terms to a 3D physical dice callback and falling back
/// to [RNGRoller] for non-polyhedral or oversized pools.
final class MythicDiceEngine {
  MythicDiceEngine({
    required this.onPhysicalRoll,
    Random? fallbackRandom,
  }) : _fallback = RNGRoller(fallbackRandom);

  final PhysicalRollCallback onPhysicalRoll;
  final RNGRoller _fallback;

  /// Parses and rolls [rawExpression]. Throws [FormatException] on empty
  /// or invalid dice notation.
  Future<MythicRollRecord> roll(String rawExpression) async {
    final expr = rawExpression.trim();
    if (expr.isEmpty) {
      throw const FormatException('Enter a dice expression (e.g. 2d6+4)');
    }

    var used3d = false;
    final roller = CallbackDiceRoller(
      rollCallback: ({
        required int ndice,
        required int nsides,
        required int min,
        required DieType dieType,
      }) async {
        if (min == 1 && dieType == DieType.polyhedral) {
          final kinds = physicalDieKindsForRequest(
            ndice: ndice,
            nsides: nsides,
          );
          if (kinds != null) {
            final raw = await onPhysicalRoll(kinds);
            used3d = true;
            return decodePhysicalFaces(
              ndice: ndice,
              nsides: nsides,
              rawFaces: raw,
            );
          }
        }
        return _fallback
            .roll(ndice: ndice, nsides: nsides, min: min, dieType: dieType)
            .toList();
      },
      rollValsCallback: <T>(
        int ndice,
        List<T> vals, {
        required DieType dieType,
      }) {
        return _fallback.rollVals<T>(ndice, vals, dieType: dieType).toList();
      },
    );

    final parsed = DiceExpression.create(expr, roller: roller);
    final summary = await parsed.roll();
    return MythicRollRecord(
      expression: expr,
      summary: summary,
      rolledIn3d: used3d,
    );
  }
}
