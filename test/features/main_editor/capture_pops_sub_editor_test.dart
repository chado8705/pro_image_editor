import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pro_image_editor/features/paint_editor/widgets/paint_canvas.dart';
import 'package:pro_image_editor/pro_image_editor.dart';

import '../../mock/mock_image.dart';

/// Pins the navigator [captureEditorImage] pops when a sub-editor is open.
///
/// With [MainEditorConfigs.enableSubEditorPage] the paint editor lives on
/// the editor's INTERNAL navigator; popping the nearest-ancestor navigator
/// instead (the pre-fix code) dismisses the HOST APP's route — the whole
/// editor screen disappears mid-capture while the sub-editor survives.
/// Found live in the homeschool app's item-L session (2026-07-14), where
/// the delivery screen owns all chrome and 📎 submit runs this exact path.
void main() {
  testWidgets(
      'captureEditorImage with enableSubEditorPage pops the paint route, '
      'not the host route', (WidgetTester tester) async {
    await tester.runAsync(() async {
      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navKey,
          home: const Scaffold(body: Text('host-screen')),
        ),
      );

      final editorKey = GlobalKey<ProImageEditorState>();
      unawaited(navKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => ProImageEditor.memory(
            mockMemoryImage,
            key: editorKey,
            configs: ProImageEditorConfigs(
              mainEditor: const MainEditorConfigs(enableSubEditorPage: true),
              paintEditor:
                  const PaintEditorConfigs(commitStrokesOnClose: true),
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
      ));
      await tester.pumpAndSettle();

      editorKey.currentState!.openPaintEditor();
      await tester.pumpAndSettle();
      expect(editorKey.currentState!.isSubEditorOpen, isTrue);

      // Draw one stroke so the capture path has uncommitted ink to keep.
      final canvas = find.byType(PaintCanvas);
      expect(canvas, findsOneWidget);
      final center = tester.getCenter(canvas);
      final gesture = await tester.startGesture(center);
      await gesture.moveTo(center + const Offset(0, 40));
      await gesture.moveTo(center + const Offset(40, 40));
      await gesture.up();
      await tester.pump();

      final captureFuture = editorKey.currentState!.captureEditorImage();
      await tester.pumpAndSettle();
      await captureFuture;

      expect(find.byType(ProImageEditor), findsOneWidget,
          reason: 'capture must close the SUB-editor, never the host '
              'route the editor screen lives on');
      expect(find.text('host-screen'), findsNothing,
          reason: 'the host route below must still be covered by the '
              'editor route');
      expect(editorKey.currentState!.isSubEditorOpen, isFalse,
          reason: 'the paint route itself is what the capture pops');
      expect(editorKey.currentState!.activeLayers, hasLength(1),
          reason: 'commitStrokesOnClose keeps the ink across the pop');
    });
  });
}
