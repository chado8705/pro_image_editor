import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pro_image_editor/features/paint_editor/widgets/paint_canvas.dart';
import 'package:pro_image_editor/pro_image_editor.dart';

import '../../mock/mock_image.dart';

/// Pins [PaintEditorConfigs.commitStrokesOnClose]: closing the paint editor
/// without tapping done commits the drawn strokes when the flag is set, and
/// keeps the classic close-means-cancel semantics when it is not.
void main() {
  Future<GlobalKey<ProImageEditorState>> pumpTestEditor(
    WidgetTester tester, {
    PaintEditorConfigs paintConfigs = const PaintEditorConfigs(),
  }) async {
    final key = GlobalKey<ProImageEditorState>();
    await tester.pumpWidget(
      MaterialApp(
        home: ProImageEditor.memory(
          mockMemoryImage,
          key: key,
          configs: ProImageEditorConfigs(
            paintEditor: paintConfigs,
            progressIndicatorConfigs: const ProgressIndicatorConfigs(
              widgets: ProgressIndicatorWidgets(
                circularProgressIndicator: SizedBox.shrink(),
              ),
            ),
            imageGeneration: const ImageGenerationConfigs(
              enableBackgroundGeneration: false,
              enableIsolateGeneration: false,
            ),
          ),
          callbacks: const ProImageEditorCallbacks(),
        ),
      ),
    );
    expect(find.byType(ProImageEditor), findsOneWidget);
    return key;
  }

  Future<void> drawStroke(WidgetTester tester) async {
    final canvas = find.byType(PaintCanvas);
    expect(canvas, findsOneWidget);
    final center = tester.getCenter(canvas);

    final gesture = await tester.startGesture(center);
    await gesture.moveTo(center + const Offset(0, 40));
    await gesture.moveTo(center + const Offset(40, 40));
    await gesture.up();
    await tester.pump();
  }

  group('PaintEditorConfigs.commitStrokesOnClose', () {
    testWidgets('default (false): close without done discards the stroke', (
      WidgetTester tester,
    ) async {
      await tester.runAsync(() async {
        final key = await pumpTestEditor(tester);
        final editor = key.currentState!..openPaintEditor();
        await tester.pumpAndSettle();
        await drawStroke(tester);

        editor.paintEditor.currentState!.close();
        await tester.pumpAndSettle();

        expect(editor.activeLayers, isEmpty,
            reason: 'upstream semantics: close means cancel');
      });
    });

    testWidgets('true: close without done commits the stroke', (
      WidgetTester tester,
    ) async {
      await tester.runAsync(() async {
        final key = await pumpTestEditor(
          tester,
          paintConfigs: const PaintEditorConfigs(commitStrokesOnClose: true),
        );
        final editor = key.currentState!..openPaintEditor();
        await tester.pumpAndSettle();
        await drawStroke(tester);

        editor.paintEditor.currentState!.close();
        await tester.pumpAndSettle();

        expect(editor.activeLayers, hasLength(1),
            reason: 'leaving the paint tool must not throw work away');
      });
    });

    testWidgets('true: close with nothing drawn commits nothing', (
      WidgetTester tester,
    ) async {
      await tester.runAsync(() async {
        final key = await pumpTestEditor(
          tester,
          paintConfigs: const PaintEditorConfigs(commitStrokesOnClose: true),
        );
        final editor = key.currentState!..openPaintEditor();
        await tester.pumpAndSettle();

        editor.paintEditor.currentState!.close();
        await tester.pumpAndSettle();

        expect(editor.activeLayers, isEmpty);
      });
    });
  });
}
