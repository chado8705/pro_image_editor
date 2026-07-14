// Flutter imports:
import 'package:flutter/material.dart';

// Package imports:
import 'package:flutter_test/flutter_test.dart';
import 'package:pro_image_editor/features/paint_editor/widgets/paint_canvas.dart';
import 'package:pro_image_editor/pro_image_editor.dart';

// Project imports:
import '../../mock/mock_image.dart';

/// Pins two properties of the partial eraser, both broken only when the
/// main and paint editor bodies differ in size (stackScale != 1 — stock
/// layouts never see it):
///
/// 1. LOCATION: an erase under the cursor must record a circle that
///    actually intersects the touched stroke's raw geometry. The
///    conversion from display space to item space is the COMBINED
///    stackScale * layerScale factor (the same one the full-stroke hit
///    test uses); dividing by layerScale alone displaced every erase.
/// 2. BOUNDS: strokes the eraser cannot reach must record NOTHING. The
///    unbounded append stamped an ErasedOffset onto every stroke on the
///    page per eraser move — each record is serialized and re-painted on
///    every frame (and flips its layer onto the saveLayer path), which is
///    a permanent, growing per-frame cost.
void main() {
  testWidgets(
      'partial erase records land on the touched stroke only, in item space, '
      'when body sizes differ', (tester) async {
    final key = GlobalKey<PaintEditorState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PaintEditor.memory(
            mockMemoryImage,
            key: key,
            initConfigs: PaintEditorInitConfigs(
              theme: ThemeData(),
              configs: const ProImageEditorConfigs(),
              mainBodySize: const Size(200, 150),
              mainImageSize: const Size(200, 150),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(PaintEditor), findsOneWidget);

    final canvas = find.byType(PaintCanvas);
    expect(canvas, findsOneWidget);
    final center = tester.getCenter(canvas);

    Future<void> drag(Offset from, List<Offset> through) async {
      final g = await tester.startGesture(from);
      for (final p in through) {
        await g.moveTo(p);
      }
      await g.up();
      await tester.pump();
    }

    // Stroke A near the canvas center; stroke B far away.
    final aPoint = center + const Offset(-20, 40);
    await drag(center + const Offset(-60, 20), [
      aPoint,
      center + const Offset(20, 60),
    ]);
    await drag(center + const Offset(150, -100), [
      center + const Offset(190, -80),
      center + const Offset(230, -60),
    ]);

    final state = key.currentState!;
    var layers = state.activeHistory.layers.whereType<PaintLayer>().toList();
    expect(layers, hasLength(2),
        reason: 'setup: two independent strokes must exist');

    // Erase ON stroke A (a point the first drag passed through on screen).
    state.setMode(PaintMode.eraser);
    await tester.pump();
    await drag(aPoint, [aPoint + const Offset(2, 2)]);

    layers = state.activeHistory.layers.whereType<PaintLayer>().toList();
    final layerA = layers[0];
    final layerB = layers[1];

    // BOUNDS: the far stroke must have recorded nothing.
    for (final item in layerB.items) {
      expect(item.erasedOffsets, isEmpty,
          reason: 'an unreachable stroke must never accumulate erase '
              'records — that cost is paid on every frame forever');
    }

    // LOCATION: the touched stroke recorded at least one circle, and that
    // circle intersects the stroke's raw geometry (erase records live in
    // item-raw space, the same space as the stroke points).
    final erased = [
      for (final item in layerA.items) ...item.erasedOffsets,
    ];
    expect(erased, isNotEmpty,
        reason: 'erasing on a stroke must record an erase');
    final rawPoints = [
      for (final item in layerA.items) ...item.offsets.whereType<Offset>(),
    ];
    final slack = layerA.items.first.strokeWidth + 1;
    final hits = erased.where((e) => rawPoints
        .any((p) => (p - e.offset).distance <= e.radius + slack));
    expect(hits, isNotEmpty,
        reason: 'the recorded erase circle must actually cover the touched '
            'part of the stroke — a stackScale error displaces it');
  });
}
