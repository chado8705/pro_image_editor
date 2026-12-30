import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '/core/models/editor_configs/text_editor_configs.dart';
import '/core/models/layers/text_layer.dart';
import '../../../../features/text_editor/widgets/rounded_background_text/rounded_background_text.dart';
import '../layer_text_span_hook.dart';

/// A widget representing a text layer in the sticker editor.
class LayerWidgetTextItem extends StatelessWidget {
  /// Creates a [LayerWidgetTextItem] with the given text layer and editor
  /// configurations.
  const LayerWidgetTextItem({
    super.key,
    required this.layer,
    required this.textEditorConfigs,
    required this.showMoveCursor,
    required this.onHitChanged,
  });

  /// The text layer represented by this widget.
  final TextLayer layer;

  /// Configuration settings for the text editor.
  final TextEditorConfigs textEditorConfigs;

  /// Notifies whether the move cursor should be shown.
  final ValueNotifier<bool> showMoveCursor;

  /// Callback function that is triggered when a hit status changes.
  ///
  /// The [onHitChanged] function takes a boolean parameter [hasHit] which
  /// indicates whether a hit has occurred (true) or not (false).
  final Function(bool hasHit) onHitChanged;

  void _handleLayerHit(bool hasHit) {
    // Update hit detection and cursor visibility state.
    if (layer.hit != hasHit || showMoveCursor.value != hasHit) {
      layer.hit = hasHit;
      showMoveCursor.value = hasHit;
    }
    layer.hit = hasHit;
    onHitChanged(hasHit);
  }

  @override
  Widget build(BuildContext context) {
    var fontSize = textEditorConfigs.initFontSize * layer.scale;
    var style = TextStyle(
      fontSize: fontSize * layer.fontScale,
      color: layer.color,
      overflow: TextOverflow.ellipsis,
    );

    final maxTextWidth = layer.maxTextWidth;

    // Get the full style including shadows
    TextStyle finalStyle;
    if (layer.textStyle != null) {
      finalStyle = layer.textStyle!.copyWith(
        fontSize: style.fontSize,
        fontWeight: layer.textStyle!.fontWeight ?? style.fontWeight,
        color: style.color,
        fontFamily: layer.textStyle!.fontFamily ?? style.fontFamily,
        shadows: layer.textStyle!.shadows ?? style.shadows,
      );
    } else {
      finalStyle = style;
    }

    // A host's own drawing of the text (see [LayerTextSpanHook]): laid out
    // as rich text so it may hold widgets, with the same margin round it as
    // the plain rendering's hit box, and the same hit report.
    final hosted = LayerTextSpanHook.build?.call(
      layer.text.toString(),
      finalStyle,
    );
    if (hosted != null) {
      final line = (TextPainter(
        text: TextSpan(text: ' ', style: finalStyle),
        textDirection: TextDirection.ltr,
      )..layout()).preferredLineHeight;
      return _HitReport(
        onHit: _handleLayerHit,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: line * 0.3,
            vertical: line * 0.1,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxTextWidth == null
                  ? double.infinity
                  : maxTextWidth * layer.scale,
            ),
            // RichText, not Text: the span carries its whole style, as the
            // plain rendering's painter does, so nothing is merged in from
            // the surrounding theme and the host can measure it exactly.
            child: RichText(
              text: hosted,
              textAlign: layer.align,
              textDirection:
                  Directionality.maybeOf(context) ?? TextDirection.ltr,
            ),
          ),
        ),
      );
    }

    return RoundedBackgroundText(
      enableHitBoxCorrection: true,
      maxTextWidth: maxTextWidth == null
          ? double.infinity
          : maxTextWidth * layer.scale,
      onHitTestResult: _handleLayerHit,
      layer.text.toString(),
      backgroundColor: layer.background,
      textAlign: layer.align,
      style: finalStyle,
      leadingDistribution: textEditorConfigs.style.leadingDistribution,
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    layer.debugFillProperties(properties);
  }
}

/// Reports whether a pointer is over the hosted text, as the plain
/// rendering's painter does from its own hit test.
class _HitReport extends SingleChildRenderObjectWidget {
  const _HitReport({required this.onHit, required super.child});
  final void Function(bool hasHit) onHit;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHitReport(onHit);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderHitReport renderObject,
  ) {
    renderObject.onHit = onHit;
  }
}

class _RenderHitReport extends RenderProxyBox {
  _RenderHitReport(this.onHit);
  void Function(bool hasHit) onHit;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final hit = size.contains(position);
    onHit(hit);
    if (hit) result.add(BoxHitTestEntry(this, position));
    return hit;
  }
}
