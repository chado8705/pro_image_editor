// Flutter imports:
import 'package:flutter/material.dart';

// Package imports:
import 'package:flutter_test/flutter_test.dart';
import 'package:pro_image_editor/features/paint_editor/widgets/paint_canvas.dart';
import 'package:pro_image_editor/pro_image_editor.dart';

// Project imports:
import '../../mock/mock_image.dart';

/// Pins the coordinate space of [PaintEditorState.buildLiveResponse].
///
/// Layers in the paint editor's history are ALREADY stored in main-editor
/// coordinates: `_transformPaintedModelToLayer` divides by the body-size fit
/// scale at stroke creation, and the paint editor's own LayerStack multiplies
/// it back for display. The exported response must therefore pass offset and
/// scale through UNCHANGED.
///
/// The upstream done-path code this fork inherited multiplied both by the fit
/// scale a second time — invisible in stock layouts (both screens share the
/// same chrome, so the scale is 1.0) and wrong the moment the main screen and
/// the paint screen differ in body size: every committed stroke came back
/// enlarged and displaced away from the page center. Found on real hardware
/// (2026-07-13): a host app whose main screen carries more chrome than the
/// paint route.
void main() {
  testWidgets(
      'buildLiveResponse exports stored geometry unchanged when the '
      'main and paint editor bodies differ in size', (tester) async {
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
              // A main-editor body deliberately much smaller than this test
              // viewport's paint body: the fit scale is far from 1, so a
              // wrongly re-applied conversion cannot hide.
              mainBodySize: const Size(200, 150),
              mainImageSize: const Size(200, 150),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(PaintEditor), findsOneWidget);

    // Draw one freehand stroke, off-center so the offset is non-trivial.
    final canvas = find.byType(PaintCanvas);
    expect(canvas, findsOneWidget);
    final center = tester.getCenter(canvas);
    final gesture = await tester.startGesture(center + const Offset(-60, 30));
    await gesture.moveTo(center + const Offset(-20, 60));
    await gesture.moveTo(center + const Offset(20, 30));
    await gesture.up();
    await tester.pump();

    final state = key.currentState!;
    final stored = state.activeHistory.layers.whereType<PaintLayer>().single;

    // Guard: the setup really produced a fit scale != 1 (the stored scale is
    // 1/fitScale). If this ever fails, the test is no longer testing the
    // mismatched-body case and must be fixed, not deleted.
    expect(stored.scale, isNot(closeTo(1, 0.01)),
        reason: 'test setup must run with differing body sizes');

    final response = state.buildLiveResponse();
    expect(response, isNotNull);
    final exported = response!.layers.whereType<PaintLayer>().single;

    // The stored layer is already in main-editor coordinates; the export
    // must not convert it again.
    expect(exported.scale, closeTo(stored.scale, 1e-9),
        reason: 'scale must pass through unchanged');
    expect(exported.offset.dx, closeTo(stored.offset.dx, 1e-6),
        reason: 'offset.dx must pass through unchanged');
    expect(exported.offset.dy, closeTo(stored.offset.dy, 1e-6),
        reason: 'offset.dy must pass through unchanged');

    // And it must be a copy — committing must never mutate the live canvas.
    expect(identical(exported, stored), isFalse,
        reason: 'export must be an id-preserving copy, not the live layer');
  });
}
