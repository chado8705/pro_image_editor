import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pro_image_editor/features/paint_editor/widgets/paint_canvas.dart';
import 'package:pro_image_editor/pro_image_editor.dart';

import '../../mock/mock_image.dart';

/// Pins the live-ink export contract: `exportStateHistory` must include the
/// strokes of an OPEN paint editor — ink the user drew but never committed by
/// tapping done. Without it, an autosave taken mid-drawing exports the page
/// as it was before the paint session, and a restore silently loses the ink.
void main() {
  const exportConfigs = ExportEditorConfigs(
    enableMinify: false,
    historySpan: ExportHistorySpan.current,
  );

  Future<GlobalKey<ProImageEditorState>> pumpTestEditor(
    WidgetTester tester,
  ) async {
    final key = GlobalKey<ProImageEditorState>();
    await tester.pumpWidget(
      MaterialApp(
        home: ProImageEditor.memory(
          mockMemoryImage,
          key: key,
          configs: const ProImageEditorConfigs(
            progressIndicatorConfigs: ProgressIndicatorConfigs(
              widgets: ProgressIndicatorWidgets(
                circularProgressIndicator: SizedBox.shrink(),
              ),
            ),
            imageGeneration: ImageGenerationConfigs(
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

  /// Draws one freehand stroke on the open paint editor's canvas.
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

  List<dynamic> exportedCurrentLayers(Map<String, dynamic> map) {
    final history = (map['history'] as List?) ?? [];
    if (history.isEmpty) return [];
    return ((history.last as Map)['layers'] as List?) ?? [];
  }

  group('exportStateHistory with an open paint editor', () {
    testWidgets('includes an uncommitted (no done tapped) stroke', (
      WidgetTester tester,
    ) async {
      await tester.runAsync(() async {
        final key = await pumpTestEditor(tester);
        final editor = key.currentState!..openPaintEditor();
        await tester.pumpAndSettle();

        // Control: nothing drawn yet — the export must stay empty, so the
        // augmentation cannot fire spuriously.
        final before = await (await editor.exportStateHistory(
          configs: exportConfigs,
        )).toMap();
        expect(exportedCurrentLayers(before), isEmpty);

        await drawStroke(tester);

        // The user never tapped done: the paint editor is still open.
        final after = await (await editor.exportStateHistory(
          configs: exportConfigs,
        )).toMap();

        expect(exportedCurrentLayers(after), hasLength(1),
            reason: 'ink drawn in the open paint editor must be exported');
        expect((after['references'] as Map), hasLength(1));

        // The live export must not have committed anything for real: the
        // main editor's own history is untouched (done/cancel still decide).
        expect(editor.activeLayers, isEmpty);
      });
    });

    testWidgets('done still commits exactly one layer (refactor regression)', (
      WidgetTester tester,
    ) async {
      await tester.runAsync(() async {
        final key = await pumpTestEditor(tester);
        final editor = key.currentState!..openPaintEditor();
        await tester.pumpAndSettle();
        await drawStroke(tester);

        editor.paintEditor.currentState!.done();
        await tester.pumpAndSettle();

        expect(editor.activeLayers, hasLength(1));

        final map = await (await editor.exportStateHistory(
          configs: exportConfigs,
        )).toMap();
        expect(exportedCurrentLayers(map), hasLength(1));
      });
    });
  });
}
