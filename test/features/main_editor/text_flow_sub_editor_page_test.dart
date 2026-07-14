import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pro_image_editor/features/paint_editor/widgets/paint_canvas.dart';
import 'package:pro_image_editor/pro_image_editor.dart';

import '../../mock/mock_image.dart';

/// Drives the homeschool app's "T" flow under its exact editor config —
/// internal sub-editor navigator + every bar hook nulled out — to prove
/// the text path is sound at the package level: paint open → done()
/// commits the ink and pops on the INTERNAL navigator → openTextEditor
/// → type → done → the text layer lands beside the paint layer.
///
/// Evidence test for the v0.3.3 hand-test finding ("T shows Back to
/// Writing but I can't add text"): the app previously left paint via
/// PaintEditorState.close(), which does NOT pop when the host supplies
/// onCloseEditor — it invokes that callback instead, so text mode was
/// entered through an accidental PopScope chain. done() is the
/// deterministic path this test pins.
void main() {
  testWidgets(
      'paint done() then openTextEditor adds a text layer beside the ink '
      '(enableSubEditorPage + nulled bar hooks)', (WidgetTester tester) async {
    await tester.runAsync(() async {
      final editorKey = GlobalKey<ProImageEditorState>();
      await tester.pumpWidget(
        MaterialApp(
          home: ProImageEditor.memory(
            mockMemoryImage,
            key: editorKey,
            configs: ProImageEditorConfigs(
              mainEditor: MainEditorConfigs(
                enableSubEditorPage: true,
                widgets: MainEditorWidgets(
                  appBar: (editor, stream) => null,
                  bottomBar: (editor, stream, key) => ReactiveWidget(
                    stream: stream,
                    builder: (_) => SizedBox(key: key, width: 0, height: 0),
                  ),
                ),
              ),
              paintEditor: PaintEditorConfigs(
                commitStrokesOnClose: true,
                widgets: PaintEditorWidgets(
                  appBar: (state, stream) => null,
                  bottomBar: (state, stream) => null,
                  colorPicker: (state, stream, color, setColor) =>
                      ReactiveWidget(
                    stream: stream,
                    builder: (_) => const SizedBox.shrink(),
                  ),
                ),
              ),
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

      final editor = editorKey.currentState!..openPaintEditor();
      await tester.pumpAndSettle();
      expect(editor.isSubEditorOpen, isTrue);

      final canvas = find.byType(PaintCanvas);
      final center = tester.getCenter(canvas);
      final gesture = await tester.startGesture(center);
      await gesture.moveTo(center + const Offset(0, 40));
      await gesture.moveTo(center + const Offset(40, 40));
      await gesture.up();
      await tester.pump();

      // The deterministic leave-paint: commit + pop on the paint route's
      // OWN navigator (close() would call the host's onCloseEditor).
      editor.paintEditor.currentState!.done();
      await tester.pumpAndSettle();
      expect(editor.isSubEditorOpen, isFalse);
      expect(editor.activeLayers, hasLength(1),
          reason: 'done() commits the drawn stroke');

      editor.openTextEditor();
      await tester.pumpAndSettle();
      expect(editor.isSubEditorOpen, isTrue,
          reason: 'the text editor must actually open on the internal '
              'navigator');
      expect(find.byType(EditableText), findsWidgets,
          reason: 'the text input must be on screen and focusable');

      await tester.enterText(find.byType(EditableText).first, 'hello');
      await tester.pump();
      editor.textEditor.currentState!.done();
      await tester.pumpAndSettle();

      expect(editor.isSubEditorOpen, isFalse);
      expect(editor.activeLayers, hasLength(2),
          reason: 'the text layer lands beside the committed ink');
      expect(editor.activeLayers.whereType<TextLayer>().single.text, 'hello');
    });
  });
}
