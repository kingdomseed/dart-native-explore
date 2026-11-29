// Unit tests for the pure-Dart mythic_dice_parser ↔ dart3d 3D bridge
// (`mythic_dice_bridge.dart`) and dynamic multi-die scene composition.
// ignore_for_file: implementation_imports

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dart3d/src/fsceneb_reader.dart';
import 'package:dart3d/src/scene_model.dart';
import 'package:dart3d_example/dice_table_scene.dart';
import 'package:dart3d_example/mythic_dice_bridge.dart';
import 'package:test/test.dart';

Uint8List? _bytesFromDisk(String key) {
  final file = File(key);
  return file.existsSync() ? file.readAsBytesSync() : null;
}

void main() {
  group('physicalDieKindsForRequest', () {
    test('maps standard RPG polyhedra and percentile pairs', () {
      expect(physicalDieKindsForRequest(ndice: 1, nsides: 4), ['d4']);
      expect(
        physicalDieKindsForRequest(ndice: 4, nsides: 6),
        ['d6', 'd6', 'd6', 'd6'],
      );
      expect(physicalDieKindsForRequest(ndice: 2, nsides: 8), ['d8', 'd8']);
      expect(physicalDieKindsForRequest(ndice: 1, nsides: 10), ['d10u']);
      expect(physicalDieKindsForRequest(ndice: 1, nsides: 12), ['d12']);
      expect(physicalDieKindsForRequest(ndice: 2, nsides: 20), ['d20', 'd20']);
      expect(
        physicalDieKindsForRequest(ndice: 1, nsides: 100),
        ['d10t', 'd10u'],
      );
      expect(
        physicalDieKindsForRequest(ndice: 2, nsides: 100),
        ['d10t', 'd10u', 'd10t', 'd10u'],
      );
    });

    test('returns null for unsupported sides or oversized pools', () {
      expect(physicalDieKindsForRequest(ndice: 0, nsides: 6), isNull);
      expect(physicalDieKindsForRequest(ndice: 1, nsides: 3), isNull);
      expect(physicalDieKindsForRequest(ndice: 1, nsides: 7), isNull);
      expect(
        physicalDieKindsForRequest(ndice: kMaxPhysicalDice + 1, nsides: 6),
        isNull,
      );
      // 7×d100 needs 14 physical dice (> 12).
      expect(physicalDieKindsForRequest(ndice: 7, nsides: 100), isNull);
    });
  });

  group('decodePhysicalFaces', () {
    test('maps d10 zero face to 10', () {
      expect(
        decodePhysicalFaces(ndice: 3, nsides: 10, rawFaces: [0, 5, 9]),
        [10, 5, 9],
      );
    });

    test('combines d10t + d10u pairs into 1..100 with 00+0 = 100', () {
      expect(
        decodePhysicalFaces(
          ndice: 3,
          nsides: 100,
          rawFaces: [0, 0, 40, 7, 90, 9],
        ),
        [100, 47, 99],
      );
    });

    test('passes standard polyhedral faces through unchanged', () {
      expect(
        decodePhysicalFaces(ndice: 4, nsides: 6, rawFaces: [2, 6, 5, 4]),
        [2, 6, 5, 4],
      );
    });
  });

  group('MythicDiceEngine', () {
    test('evaluates advantage (2d20-L) from physical 3D faces', () async {
      final calls = <List<String>>[];
      final engine = MythicDiceEngine(
        onPhysicalRoll: (kinds) async {
          calls.add(kinds);
          return [4, 18];
        },
      );

      final record = await engine.roll('2d20-L');
      expect(calls, [
        ['d20', 'd20'],
      ]);
      expect(record.rolledIn3d, isTrue);
      expect(record.total, 18);
      expect(record.summary.results.map((d) => d.result), [18]);
      expect(record.summary.discarded.map((d) => d.result), [4]);
      expect(record.chips.where((c) => c.discarded), hasLength(1));
    });

    test('evaluates ability score (4d6-L) dropping lowest physical die', () async {
      final calls = <List<String>>[];
      final engine = MythicDiceEngine(
        onPhysicalRoll: (kinds) async {
          calls.add(kinds);
          return [2, 6, 5, 4];
        },
      );

      final record = await engine.roll('4d6-L');
      expect(calls, [
        ['d6', 'd6', 'd6', 'd6'],
      ]);
      expect(record.rolledIn3d, isTrue);
      expect(record.total, 15);
      expect(record.summary.discarded.map((d) => d.result), [2]);
    });

    test('evaluates modifiers (2d6+4)', () async {
      final engine = MythicDiceEngine(
        onPhysicalRoll: (kinds) async => [3, 5],
      );

      final record = await engine.roll('2d6+4');
      expect(record.rolledIn3d, isTrue);
      expect(record.total, 12);
    });

    test('evaluates percentile 1d% with 00+0 = 100', () async {
      final calls = <List<String>>[];
      final engine = MythicDiceEngine(
        onPhysicalRoll: (kinds) async {
          calls.add(kinds);
          return [0, 0];
        },
      );

      final record = await engine.roll('1d%');
      expect(calls, [
        ['d10t', 'd10u'],
      ]);
      expect(record.rolledIn3d, isTrue);
      expect(record.total, 100);
    });

    test('evaluates 1d10 mapping 0 to 10', () async {
      final calls = <List<String>>[];
      final engine = MythicDiceEngine(
        onPhysicalRoll: (kinds) async {
          calls.add(kinds);
          return [0];
        },
      );

      final record = await engine.roll('1d10');
      expect(calls, [
        ['d10u'],
      ]);
      expect(record.total, 10);
    });

    test('evaluates labeled multi-group rolls in 3D', () async {
      final calls = <List<String>>[];
      final queue = [
        [15],
        [4, 6],
      ];
      final engine = MythicDiceEngine(
        onPhysicalRoll: (kinds) async {
          calls.add(kinds);
          return queue.removeAt(0);
        },
      );

      final record = await engine.roll('"Attack": 1d20+5, "Damage": 2d6+3');
      expect(calls, [
        ['d20'],
        ['d6', 'd6'],
      ]);
      expect(record.rolledIn3d, isTrue);
      expect(record.summary.groups, isNotNull);
      expect(record.summary.groups!['Attack']!.total, 20);
      expect(record.summary.groups!['Damage']!.total, 13);
      expect(record.compactBreakdown, contains('Attack 20'));
      expect(record.compactBreakdown, contains('Damage 13'));
    });

    test('falls back cleanly to RNG for fudge dice and oversized pools', () async {
      var physicalCalls = 0;
      final engine = MythicDiceEngine(
        onPhysicalRoll: (kinds) async {
          physicalCalls++;
          return List.filled(kinds.length, 1);
        },
        fallbackRandom: Random(42),
      );

      final fudge = await engine.roll('4dF');
      expect(fudge.rolledIn3d, isFalse);
      expect(fudge.total, inInclusiveRange(-4, 4));

      final bigPool = await engine.roll('20d6');
      expect(bigPool.rolledIn3d, isFalse);
      expect(bigPool.total, inInclusiveRange(20, 120));
      expect(physicalCalls, 0);
    });

    test('throws FormatException on empty or invalid expression', () async {
      final engine = MythicDiceEngine(
        onPhysicalRoll: (kinds) async => List.filled(kinds.length, 1),
      );

      await expectLater(engine.roll('   '), throwsFormatException);
      await expectLater(engine.roll('2d6 ++'), throwsFormatException);
    });

    test('all curated presets parse and roll cleanly', () async {
      final engine = MythicDiceEngine(
        onPhysicalRoll: (kinds) async => List.filled(kinds.length, 3),
        fallbackRandom: Random(7),
      );
      for (final preset in kMythicDicePresets) {
        final record = await engine.roll(preset.expression);
        expect(record.rolledIn3d, isTrue, reason: preset.label);
      }
    });
  });

  group('buildDiceTable dynamic diceKinds', () {
    test('4d6 shares one d6 geometry/material payload across 4 nodes', () {
      final scene = buildDiceTable(
        bytesFor: _bytesFromDisk,
        diceKinds: const ['d6', 'd6', 'd6', 'd6'],
      )!;
      final doc = scene.document;
      expect(scene.dice, hasLength(4));
      expect(scene.dice.every((d) => d.label == 'd6'), isTrue);
      expect(scene.dice.map((d) => d.node).toSet(), hasLength(4));

      final geometries = <LocalId>{};
      final materials = <LocalId>{};
      for (final die in scene.dice) {
        final node = doc.nodes[die.node]!;
        final mesh = node.components.firstWhere((c) => c.type == 'mesh');
        geometries.add((mesh.properties['geometry'] as ResourceRefValue).id);
        materials.add((mesh.properties['material'] as ResourceRefValue).id);
      }
      expect(geometries, hasLength(1));
      expect(materials, hasLength(1));

      // 1 unique d6 (3 payloads) + rim gradient + 8 rim pieces × 2 + logo payloads.
      final logo = readFsceneb(_bytesFromDisk(kLogoAsset)!);
      expect(doc.payloads, hasLength(3 + 1 + 8 * 2 + logo.payloads.length));
    });
  });
}
