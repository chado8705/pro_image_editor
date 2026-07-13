import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pro_image_editor/features/paint_editor/controllers/paint_controller.dart';
import 'package:pro_image_editor/features/paint_editor/widgets/paint_canvas.dart';
import 'package:pro_image_editor/pro_image_editor.dart';

/// Tests for [PaintEditorConfigs.canPaintWithKind] — the device-kind filter.
///
/// The defect this feature fixes: with no filter, a palm
/// ([PointerDeviceKind.touch]) that lands BEFORE a stylus latches the canvas
/// (multi-touch detection) and locks the stylus out entirely — the child
/// plants her hand, goes to write, and nothing happens.
void main() {
  PaintController newCtrl() => PaintController(
    color: Colors.red,
    mode: PaintMode.freeStyle,
    fill: false,
    strokeWidth: 1,
    strokeMultiplier: 1,
    opacity: 1,
  );

  Future<GlobalKey<PaintCanvasState>> pumpCanvas(
    WidgetTester tester,
    PaintController ctrl,
    List<PaintedModel> created, {
    bool Function(PointerDeviceKind kind)? canPaintWithKind,
  }) async {
    final GlobalKey<PaintCanvasState> canvasKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PaintCanvas(
            layers: const [],
            key: canvasKey,
            drawAreaSize: const Size(1000, 1000),
            editorBodySize: const Size(1000, 1000),
            layerStackScaleFactor: 1,
            paintCtrl: ctrl,
            eraserMode: EraserMode.partial,
            eraserRadius: 8.0,
            paintEditorConfigs: PaintEditorConfigs(
              canPaintWithKind: canPaintWithKind,
            ),
            onRefresh: () {},
            onCreated: created.add,
            onRemoveLayer: (List<String> value) {},
            onRemovePartialStart: () {},
            onRemovePartialEnd: (bool hasRemovedAreas) {},
            onTap: (TapDownDetails details) {},
          ),
        ),
      ),
    );
    return canvasKey;
  }

  group('PaintEditorConfigs.canPaintWithKind', () {
    testWidgets(
      'stylus still draws when a palm (touch) landed first — the lockout case',
      (WidgetTester tester) async {
        final ctrl = newCtrl();
        final created = <PaintedModel>[];
        final key = await pumpCanvas(
          tester,
          ctrl,
          created,
          canPaintWithKind: (kind) => kind == PointerDeviceKind.stylus,
        );
        final center = tester.getCenter(find.byKey(key));

        // The palm lands first and stays down while the pen writes.
        final palm = await tester.startGesture(
          center + const Offset(100, 200),
          kind: PointerDeviceKind.touch,
        );
        await palm.moveBy(const Offset(3, 3));

        final pen = await tester.startGesture(
          center,
          kind: PointerDeviceKind.stylus,
        );
        await pen.moveTo(center + const Offset(0, 50));
        await pen.moveTo(center + const Offset(50, 50));
        await pen.up();
        await palm.up();

        expect(created, hasLength(1),
            reason: 'a palm resting on the canvas must not lock the pen out');
        expect(created.single.offsets.length, greaterThanOrEqualTo(3));
      },
    );

    testWidgets('a rejected device kind draws nothing', (
      WidgetTester tester,
    ) async {
      final ctrl = newCtrl();
      final created = <PaintedModel>[];
      final key = await pumpCanvas(
        tester,
        ctrl,
        created,
        canPaintWithKind: (kind) => kind == PointerDeviceKind.stylus,
      );
      final center = tester.getCenter(find.byKey(key));

      final palm = await tester.startGesture(
        center,
        kind: PointerDeviceKind.touch,
      );
      await palm.moveTo(center + const Offset(50, 50));
      await palm.up();

      expect(created, isEmpty);
      expect(ctrl.start, isNull);
    });

    testWidgets('null filter keeps the previous behavior (touch draws)', (
      WidgetTester tester,
    ) async {
      final ctrl = newCtrl();
      final created = <PaintedModel>[];
      final key = await pumpCanvas(tester, ctrl, created);
      final center = tester.getCenter(find.byKey(key));

      final finger = await tester.startGesture(
        center,
        kind: PointerDeviceKind.touch,
      );
      await finger.moveTo(center + const Offset(0, 50));
      await finger.moveTo(center + const Offset(50, 50));
      await finger.up();

      expect(created, hasLength(1));
    });
  });
}
