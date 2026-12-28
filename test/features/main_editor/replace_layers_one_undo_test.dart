// Begun as a trial (Dec 27, 2026; step 3 of the homeschool app's design order of
// work); since the slice it pins PaintEditorState.replaceLayers.
// Can "her strokes out, a clean mark or a text box in" be ONE history step, so
// that one Undo gives her ink back? Uses only the editor's existing calls.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pro_image_editor/pro_image_editor.dart';

import '../../mock/mock_image.dart';

void main() {
  const configs = ProImageEditorConfigs(
    progressIndicatorConfigs: ProgressIndicatorConfigs(
      widgets: ProgressIndicatorWidgets(
        circularProgressIndicator: SizedBox.shrink(),
      ),
    ),
    imageGeneration: ImageGenerationConfigs(
      enableIsolateGeneration: false,
      enableBackgroundGeneration: false,
    ),
  );

  PaintLayer stroke(Offset offset, {PaintMode mode = PaintMode.freeStyle}) {
    return PaintLayer(
      item: PaintedModel(
        mode: mode,
        offsets: const [Offset(0, 0), Offset(20, 20)],
        erasedOffsets: const [],
        color: Colors.black,
        strokeWidth: 4,
        opacity: 1,
      ),
      rawSize: const Size(20, 20),
      opacity: 1,
      offset: offset,
    );
  }

  Future<ProImageEditorState> pumpEditor(WidgetTester tester) async {
    final key = GlobalKey<ProImageEditorState>();
    await tester.pumpWidget(MaterialApp(
      home: ProImageEditor.memory(
        mockMemoryImage,
        key: key,
        configs: configs,
        callbacks: ProImageEditorCallbacks(
          onImageEditingComplete: (Uint8List bytes) async {},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return key.currentState!;
  }

  testWidgets('two strokes become one text box in ONE step; one undo restores',
      (tester) async {
    final state = await pumpEditor(tester);
    final a = stroke(const Offset(-40, 0));
    final b = stroke(const Offset(-20, 0));
    final other = stroke(const Offset(60, 60));
    state
      ..addLayer(a, autoCorrectZoomOffset: false)
      ..addLayer(b, autoCorrectZoomOffset: false)
      ..addLayer(other, autoCorrectZoomOffset: false);
    await tester.pumpAndSettle();
    expect(state.activeLayers.length, 3);

    // The conversion: her two strokes out, one text box in, as ONE history step.
    final text = TextLayer(text: '0.2', offset: const Offset(-30, 0));
    final kept = [
      for (final l in state.activeLayers)
        if (l.id != a.id && l.id != b.id) l,
    ];
    state.addHistory(layers: [...kept, text]);
    // ignore: invalid_use_of_protected_member
    state.setState(() {});
    await tester.pumpAndSettle();
    expect(state.activeLayers.whereType<TextLayer>().length, 1);
    expect(state.activeLayers.whereType<PaintLayer>().length, 1);

    // ONE undo: her two strokes are back and the text box is gone.
    state.undoAction();
    await tester.pumpAndSettle();
    expect(state.activeLayers.whereType<TextLayer>().length, 0);
    expect(state.activeLayers.whereType<PaintLayer>().length, 3);

    // Redo puts the conversion back.
    state.redoAction();
    await tester.pumpAndSettle();
    expect(state.activeLayers.whereType<TextLayer>().length, 1);
    expect(state.activeLayers.whereType<PaintLayer>().length, 1);
  });

  testWidgets('a stroke becomes a clean mark (a small filled circle) in ONE step',
      (tester) async {
    final state = await pumpEditor(tester);
    final hers = stroke(const Offset(10, 10));
    state.addLayer(hers, autoCorrectZoomOffset: false);
    await tester.pumpAndSettle();

    final mark = PaintLayer(
      item: PaintedModel(
        mode: PaintMode.circle,
        offsets: const [Offset(0, 0), Offset(8, 8)],
        erasedOffsets: const [],
        color: Colors.black,
        strokeWidth: 2,
        opacity: 1,
        fill: true,
      ),
      rawSize: const Size(8, 8),
      opacity: 1,
      offset: const Offset(12, 12),
    );
    state.addHistory(layers: [
      for (final l in state.activeLayers)
        if (l.id != hers.id) l,
      mark,
    ]);
    // ignore: invalid_use_of_protected_member
    state.setState(() {});
    await tester.pumpAndSettle();
    final only = state.activeLayers.whereType<PaintLayer>().single;
    expect(only.item.mode, PaintMode.circle);

    state.undoAction();
    await tester.pumpAndSettle();
    final back = state.activeLayers.whereType<PaintLayer>().single;
    expect(back.item.mode, PaintMode.freeStyle);
  });

  // THE CASE THAT MATTERS: the pen is OPEN (the app is always in the pen). The
  // pen keeps its own history. Can a stroke there be replaced by a clean mark
  // in one step, undone in one, and does the mark reach the page on close?
  testWidgets('pen open: a stroke replaced by a mark is one step and commits',
      (tester) async {
    await tester.runAsync(() async {
      final key = GlobalKey<ProImageEditorState>();
      await tester.pumpWidget(MaterialApp(
        home: ProImageEditor.memory(
          mockMemoryImage,
          key: key,
          configs: configs.copyWith(
            paintEditor: const PaintEditorConfigs(commitStrokesOnClose: true),
          ),
          callbacks: ProImageEditorCallbacks(
            onImageEditingComplete: (Uint8List bytes) async {},
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final editor = key.currentState!..openPaintEditor();
      await tester.pumpAndSettle();
      final pen = editor.paintEditor.currentState!;

      PaintedModel model(PaintMode mode, {bool fill = false}) => PaintedModel(
            mode: mode,
            offsets: const [Offset(100, 100), Offset(120, 120)],
            erasedOffsets: const [],
            color: Colors.black,
            strokeWidth: 4,
            opacity: 1,
            fill: fill,
          );
      pen.addPainting(model(PaintMode.freeStyle)); // her stroke
      await tester.pump();
      expect(pen.activeHistory.layers.length, 1);
      final hers = pen.activeHistory.layers.single;

      // The replacement, as ONE history step (PaintEditorState.replaceLayers).
      final mark = PaintLayer(
        item: model(PaintMode.circle, fill: true),
        rawSize: const Size(20, 20),
        opacity: 1,
        offset: const Offset(10, 10),
        meta: const {'mark': 'tick', 'count': 4},
      );
      expect(pen.replaceLayers(removeIds: [hers.id], add: [mark]), isTrue);
      expect(pen.replaceLayers(removeIds: ['no-such-layer']), isFalse);
      await tester.pump();
      expect(pen.activeHistory.layers.length, 1);
      expect((pen.activeHistory.layers.single as PaintLayer).item.mode,
          PaintMode.circle);

      pen.undoAction(); // ONE undo: her stroke is back
      await tester.pump();
      expect((pen.activeHistory.layers.single as PaintLayer).item.mode,
          PaintMode.freeStyle);
      pen.redoAction();
      await tester.pump();

      pen.close(); // leaving the pen commits what is there
      await tester.pumpAndSettle();
      expect(editor.activeLayers.whereType<PaintLayer>().length, 1);
      final onPage = editor.activeLayers.whereType<PaintLayer>().single;
      expect(onPage.item.mode, PaintMode.circle);
      // what the mark IS rides with it onto the page and into the saved state
      expect(onPage.meta, {'mark': 'tick', 'count': 4});
      final saved = await editor.exportStateHistory(
        configs: const ExportEditorConfigs(
          historySpan: ExportHistorySpan.current,
        ),
      );
      expect((await saved.toMap()).toString(), contains('count: 4'));
    });
  });

  // A layer tagged `eraseWhole` is ONE thing: the partial eraser takes it out
  // whole, in the same step as the erase, and one undo brings it back intact.
  // An untagged stroke under the same sweep is only nicked, as before.
  testWidgets('pen open: the partial eraser removes a tagged layer WHOLE',
      (tester) async {
    await tester.runAsync(() async {
      final key = GlobalKey<ProImageEditorState>();
      await tester.pumpWidget(MaterialApp(
        home: ProImageEditor.memory(
          mockMemoryImage,
          key: key,
          configs: configs.copyWith(
            paintEditor: const PaintEditorConfigs(
              commitStrokesOnClose: true,
              eraserMode: EraserMode.partial,
            ),
          ),
          callbacks: ProImageEditorCallbacks(
            onImageEditingComplete: (Uint8List bytes) async {},
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final editor = key.currentState!..openPaintEditor();
      await tester.pumpAndSettle();
      final pen = editor.paintEditor.currentState!;

      PaintLayer tall(Offset at, {Map<String, dynamic>? meta}) => PaintLayer(
            item: PaintedModel(
              mode: PaintMode.line,
              offsets: const [Offset(3, 3), Offset(3, 63)],
              erasedOffsets: const [],
              color: Colors.black,
              strokeWidth: 6,
              opacity: 1,
            ),
            rawSize: const Size(6, 66),
            opacity: 1,
            offset: at,
            meta: meta,
          );
      final mark = tall(const Offset(-40, 0), meta: {'eraseWhole': true});
      final plain = tall(const Offset(40, 0));
      pen.replaceLayers(removeIds: const [], add: [mark, plain]);
      await tester.pump();
      expect(pen.activeHistory.layers.length, 2);

      // the eraser swept level across the middle of both
      pen.setMode(PaintMode.eraser);
      await tester.pump();
      final c = tester.getCenter(find.byType(PaintEditor));
      final g = await tester.startGesture(c + const Offset(-70, 0));
      for (var x = -70.0; x <= 70; x += 5) {
        await g.moveTo(c + Offset(x, 0));
        await tester.pump(const Duration(milliseconds: 10));
      }
      await g.up();
      await tester.pump();

      final left = pen.activeHistory.layers.whereType<PaintLayer>().toList();
      expect([for (final l in left) l.id], [plain.id]); // the mark is gone, whole
      expect(left.single.item.erasedOffsets, isNotEmpty); // the stroke is nicked
      expect([for (final l in pen.activeHistory.removedLayers) l.id],
          contains(mark.id));

      pen.undoAction(); // ONE undo: the mark is back, with nothing rubbed out
      await tester.pump();
      final back = pen.activeHistory.layers
          .whereType<PaintLayer>()
          .firstWhere((l) => l.id == mark.id);
      expect(back.item.erasedOffsets, isEmpty);
    });
  });
}
