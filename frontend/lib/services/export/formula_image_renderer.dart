// GUIDE: Draws a math formula as a picture (for the PDF export).
// TAGALOG: Ginagawang larawan ang formula para sa PDF.

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_math_fork/flutter_math.dart';

// The picture and its size (Larawan at laki nito)
/// A formula drawn as a PNG, with its size in PDF points.
class FormulaImage {
  const FormulaImage({
    required this.png,
    required this.width,
    required this.height,
  });

  final Uint8List png;
  final double width;
  final double height;
}

/// Draws [latex] as an image [fontSize] points high. [display] uses the
/// display style of the screen's formula blocks; otherwise the inline
/// text style. Returns null when the formula cannot be drawn, so the
/// caller can write it as readable text instead.
typedef FormulaImageRenderer =
    Future<FormulaImage?> Function(
      String latex, {
      required bool display,
      required double fontSize,
    });

// Renders LaTeX to an image (Ginagawang larawan ang LaTeX)
/// Renders formulas with the same Math.tex renderer as the screen, off
/// screen, so the PDF shows the math the user saw.
class MathTexImageRenderer {
  MathTexImageRenderer({required this.view, this.pixelRatio = 4});

  /// The view whose platform settings the off-screen tree uses.
  final ui.FlutterView view;

  /// Image pixels per PDF point. 4 prints sharply at about 290 dpi.
  final double pixelRatio;

  // Wide enough that a long formula is never squeezed; the PDF scales
  // it down to the page.
  static const double _maxLogicalWidth = 4000;
  static const double _maxLogicalHeight = 2000;

  Future<FormulaImage?> call(
    String latex, {
    required bool display,
    required double fontSize,
  }) async {
    if (latex.trim().isEmpty) {
      return null;
    }

    bool failed = false;

    final Widget formula = Math.tex(
      latex,
      mathStyle: display ? MathStyle.display : MathStyle.text,
      textStyle: TextStyle(fontSize: fontSize, color: Colors.black),
      onErrorFallback: (_) {
        failed = true;
        return const SizedBox.shrink();
      },
    );

    final ui.Image? image = await _render(formula);

    if (image == null) {
      return null;
    }

    try {
      if (failed || image.width == 0 || image.height == 0) {
        return null;
      }

      final ByteData? bytes = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );

      if (bytes == null) {
        return null;
      }

      return FormulaImage(
        png: bytes.buffer.asUint8List(),
        width: image.width / pixelRatio,
        height: image.height / pixelRatio,
      );
    } finally {
      image.dispose();
    }
  }

  // Paints the widget off-screen (Pinipinta sa labas ng screen)
  Future<ui.Image?> _render(Widget child) async {
    final RenderRepaintBoundary boundary = RenderRepaintBoundary();

    final RenderView renderView = RenderView(
      view: view,
      child: RenderPositionedBox(alignment: Alignment.topLeft, child: boundary),
      configuration: const ViewConfiguration(
        logicalConstraints: BoxConstraints(
          maxWidth: _maxLogicalWidth,
          maxHeight: _maxLogicalHeight,
        ),
        physicalConstraints: BoxConstraints(
          maxWidth: _maxLogicalWidth,
          maxHeight: _maxLogicalHeight,
        ),
      ),
    );

    final PipelineOwner pipelineOwner = PipelineOwner();
    final BuildOwner buildOwner = BuildOwner(focusManager: FocusManager());

    pipelineOwner.rootNode = renderView;
    renderView.prepareInitialFrame();

    final RenderObjectToWidgetElement<RenderBox> root =
        RenderObjectToWidgetAdapter<RenderBox>(
          container: boundary,
          child: MediaQuery(
            data: const MediaQueryData(),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: child,
            ),
          ),
        ).attachToRenderTree(buildOwner);

    try {
      buildOwner.buildScope(root);
      buildOwner.finalizeTree();
      pipelineOwner.flushLayout();
      pipelineOwner.flushCompositingBits();
      pipelineOwner.flushPaint();

      if (!boundary.hasSize || boundary.size.isEmpty) {
        return null;
      }

      return await boundary.toImage(pixelRatio: pixelRatio);
    } finally {
      // Unmount the off-screen tree.
      RenderObjectToWidgetAdapter<RenderBox>(
        container: boundary,
      ).attachToRenderTree(buildOwner, root);
      buildOwner.finalizeTree();
      pipelineOwner.rootNode = null;
    }
  }
}
