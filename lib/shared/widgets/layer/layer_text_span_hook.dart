import 'package:flutter/widgets.dart';

/// A host's own drawing of a text layer's text (the homeschool app, Dec 30,
/// 2026: math shown with stacked fractions). When [build] is set and returns
/// a span, the layer is laid out from that span, which may hold
/// [WidgetSpan]s, in place of the plain text; the layer's stored text is
/// never touched. Null (the default), or a null result, keeps the editor's
/// own rendering exactly as it was.
class LayerTextSpanHook {
  LayerTextSpanHook._();

  /// The host's builder. [text] is the layer's text and [style] the style
  /// the editor would have drawn it in.
  static InlineSpan? Function(String text, TextStyle style)? build;
}
