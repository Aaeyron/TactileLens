// GUIDE: Offline scan on the phone: finds text and formulas, reads them, then makes Braille.
// TAGALOG: Offline na scan sa phone: hinahanap at binabasa ang text at formula, tapos gumagawa ng Braille.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../../models/ai/scan_document_result.dart';
import '../../models/ai/scan_stage.dart';
import '../../models/ai/scan_processing_mode.dart';
import '../../utils/math_text_formatter.dart';
import '../braille/formula_braille_guard.dart';
import '../braille/offline_agreement_holds.dart';
import '../braille/offline_braille_holds.dart';
import '../braille/offline_braille_service.dart';
import 'paddle_onnx_native_service.dart';

// Offline scanner (Tagascan na offline)
/// Offline scanning (no internet) for printed English text and
/// General Algebra:
///
///   PP-DocLayoutV3 (layout + reading order)
///   + PP-OCRv6 (text lines)
///   + PP-FormulaNet_plus-S (equations -> LaTeX)
///   on ONNX Runtime, then offline Braille via Liblouis.
///
/// Returns the same [ScanDocumentResult] shape as before, so the scan,
/// result and history screens work unchanged.
class OfflineOcrService {
  /// Saved with every on-device scan; History reads it to show
  /// "On this device" (see [ScanProcessingMode.fromPipelineVersion]).
  static const String pipelineVersion =
      '${ScanProcessingMode.onDevicePipelinePrefix}onnx-v1';

  /// Same text as ROOT_REASON in the AI service's formula_braille_guard.py.
  static const String rootReviewReason = FormulaBrailleGuard.rootReason;

  // Why the offline pipeline flagged a block (needs_review). Shown in the
  // "Needs review" note; the block keeps its Braille.
  static const String lowConfidenceReason = 'low OCR confidence';
  static const String fallbackMathReason =
      'math found in a text line and read by the formula model';
  static const String formulaUnreadReason =
      'the formula could not be read; this is the OCR text';
  static const String unfinishedFormulaReason = 'the formula may be incomplete';
  static const String possibleExponentReason =
      'a small raised number (an exponent) may have been missed';

  // Why a block was held for review (Bakit naka-hold ang block)
  /// The reason for a block the offline pipeline flagged, from where it
  /// came from (OfflineDocumentPipeline.kt "source"). Empty if not flagged.
  @visibleForTesting
  static String reviewReasonFor(OfflineDocumentBlock source) {
    if (!source.needsReview) {
      return '';
    }

    return switch (source.source) {
      'formula_fallback' => fallbackMathReason,
      'ocr_fallback' => formulaUnreadReason,
      'formula' => unfinishedFormulaReason,
      'exponent_check' => possibleExponentReason,
      _ => lowConfidenceReason,
    };
  }

  // True if it has a square root (Totoo kung may square root)
  /// Whether formula [content] (LaTeX or Unicode) contains a root.
  @visibleForTesting
  static bool containsRoot(String content) =>
      FormulaBrailleGuard.containsRoot(content);

  OfflineOcrService({
    PaddleOnnxNativeService? onnxService,
    OfflineBrailleService? brailleService,
    this.threadCount = 4,
  }) : _onnxService = onnxService ?? const PaddleOnnxNativeService(),
       _brailleService = brailleService ?? const OfflineBrailleService();

  final PaddleOnnxNativeService _onnxService;
  final OfflineBrailleService _brailleService;

  /// CPU threads for the ONNX models.
  final int threadCount;

  bool _modelsLoaded = false;
  bool _disposed = false;
  Future<void>? _loading;

  // True when models are loaded (Totoo kapag naka-load ang model)
  /// Whether the offline models are already loaded in memory.
  bool get isReady => _modelsLoaded;

  /// Called as each real step of a scan starts (see [ScanStage]).
  void Function(ScanStage stage)? onStage;

  /// Shown when the models could not be loaded for a reason the teacher
  /// cannot act on (the native detail goes to the log only).
  static const String modelsUnavailableMessage =
      'On-device scanning could not start. Close TactileLens completely '
      'and open it again.';

  /// Shown when a page could not be read on the device.
  static const String scanFailedMessage =
      'This page could not be read on this device. Try again with the whole '
      'page in view and good lighting.';

  // Loads the models early (Nilo-load nang maaga ang model)
  /// Loads the offline models ahead of time (call when the scan screen
  /// opens). The very first run also copies ~350 MB of models into the
  /// app's storage, so it can take a while. Safe to call repeatedly.
  Future<void> prepare() => _ensureModelsLoaded();

  // Checks the model files (Sinusuri ang model files)
  /// Quick check of the on-device models for the Scan screen, or null when
  /// it could not run (not Android, or the check itself failed). Never
  /// throws.
  Future<OfflineModelStatus?> checkModels() async {
    if (!_onnxService.isSupported) {
      return null;
    }

    try {
      return await _onnxService.checkModels();
    } catch (error) {
      debugPrint('Offline model check failed: $error');
      return null;
    }
  }

  // Friendly error message (Magiliw na error message)
  /// The message to show for a native failure: model, storage and similar
  /// problems keep their own teacher-facing text; anything else gets
  /// [fallback] and its detail goes to the log.
  @visibleForTesting
  static String messageFor(PaddleOnnxNativeException error, String fallback) {
    if (error.isTeacherFacing) {
      return error.message;
    }

    debugPrint('Offline native error (${error.code}): ${error.message}');
    return fallback;
  }

  // Main offline scan: layout -> text/formula -> Braille (Pangunahing offline scan)
  Future<ScanDocumentResult> scanDocument(File imageFile) async {
    if (_disposed) {
      throw const OfflineOcrException(
        'The offline scanner is no longer available.',
      );
    }

    if (!await imageFile.exists()) {
      throw const OfflineOcrException('The selected image could not be found.');
    }

    if (!_onnxService.isSupported) {
      throw const OfflineOcrException(
        'Offline scanning is currently available only on Android.',
      );
    }

    final Stopwatch stopwatch = Stopwatch()..start();
    File? uprightCopy;

    try {
      if (!_modelsLoaded) {
        onStage?.call(ScanStage.preparingScanner);
      }
      await _ensureModelsLoaded();

      uprightCopy = await _uprightCopyIfRotated(imageFile);

      onStage?.call(ScanStage.readingOnDevice);
      final OfflineDocumentResult result = await _onnxService
          .scanDocumentResult(
            imagePath: (uprightCopy ?? imageFile).path,
            threadCount: threadCount,
          );

      if (result.isEmpty) {
        throw const OfflineOcrException(
          'No printed text or equations were found. Keep the whole page in '
          'view, in good lighting, and try again.',
        );
      }

      onStage?.call(ScanStage.convertingToBraille);

      final int pageWidth = math.max(result.imageWidth, 1);
      final int pageHeight = math.max(result.imageHeight, 1);
      final List<DocumentBlock> blocks = <DocumentBlock>[];

      for (final OfflineDocumentBlock source in result.blocks) {
        final String rawContent = source.content.trim();

        if (rawContent.isEmpty) {
          debugPrint(
            'Offline scan: skipped empty ${source.type} block '
            '${source.index}${source.error == null ? '' : ' (${source.error})'}',
          );
          continue;
        }

        final bool isFormula = source.isFormula;

        // What the user sees, copies, saves and hears: never LaTeX.
        // Text: printed lines are rejoined into paragraphs.
        // Formulas: LaTeX becomes readable symbols, e.g. √(x + 9) = 5.
        final String normalizedContent = isFormula
            ? _readableFormula(rawContent)
            : MathTextFormatter.ensureReadable(
                _normalizeContent(_reflowText(rawContent)),
              );

        // Formula Braille still starts from the model's LaTeX. The Kotlin
        // BrailleMathNormalizer converts it to Nemeth-ready math exactly
        // like the online server does. The LaTeX is never shown.
        final String brailleInput = isFormula
            ? _normalizeContent(rawContent)
            : normalizedContent;

        // The same formula guard as online: unsupported LaTeX, alignment
        // markup, English words in the math and roots (Liblouis has no
        // Nemeth radical) are held for review, never sent to Liblouis.
        FormulaReview review = isFormula
            ? FormulaBrailleGuard.review(rawContent)
            : FormulaReview.none;

        // On-device only, for now: formulas whose Braille would read as a
        // different formula (≠ ≤ ≥ ≈, exponent braces, set braces).
        if (isFormula && !review.needsReview) {
          review = OfflineBrailleHolds.review(rawContent);
        }

        // Agreement check: shown only when both formula models give the
        // same Braille; words read as single letters are held as well.
        if (isFormula && !review.needsReview) {
          review = OfflineAgreementHolds.review(
            rawContent,
            readingsAgree: source.readingsAgree,
          );
        }

        OfflineBrailleResult brailleResult = review.needsReview
            ? OfflineBrailleResult(
                success: false,
                code: 'nemeth',
                content: '',
                error: 'Needs review: ${review.reason}',
              )
            : await _brailleService.translateBlock(
                brailleInput,
                isFormula: isFormula,
                isTable: false,
              );

        // Catch-all for any block, as online: a symbol the Braille tables
        // do not define comes out as an escape, never shown as Braille.
        if (brailleResult.success &&
            FormulaBrailleGuard.containsBrailleEscape(brailleResult.content)) {
          review = const FormulaReview(
            needsReview: true,
            categories: <String>[FormulaBrailleGuard.unsupportedSymbol],
            reason: FormulaBrailleGuard.unsupportedSymbolReason,
          );
          brailleResult = OfflineBrailleResult(
            success: false,
            code: brailleResult.code,
            content: '',
            error: 'Needs review: ${review.reason}',
          );
        }

        final bool heldByGuard = review.needsReview;

        final int order = blocks.length;

        blocks.add(
          DocumentBlock(
            id: order,
            order: order,
            // Offline formula blocks are always equations on their own line
            // (inline math stays inside its text block), so they are display
            // formulas; DocumentLayoutView shows these on a separate line.
            type: isFormula ? 'display_formula' : 'text',
            rawContent: rawContent,
            normalizedContent: normalizedContent,
            boundingBox: <double>[
              source.left,
              source.top,
              source.right,
              source.bottom,
            ],
            polygonPoints: <List<double>>[
              <double>[source.left, source.top],
              <double>[source.right, source.top],
              <double>[source.right, source.bottom],
              <double>[source.left, source.bottom],
            ],
            isText: !isFormula,
            isFormula: isFormula,
            isTable: false,
            tableRows: const <List<String>>[],
            brailleContent: brailleResult.content,
            brailleCode: brailleResult.code,
            brailleSuccess: brailleResult.success,
            brailleError: brailleResult.error ?? '',
            // A guard hold gives its own reason; otherwise the reason the
            // pipeline flagged the block for (empty if not flagged).
            needsReview: heldByGuard || source.needsReview,
            reviewReason: heldByGuard ? review.reason : reviewReasonFor(source),
          ),
        );
      }

      if (blocks.isEmpty) {
        throw const OfflineOcrException(
          'No usable text or mathematical expressions were recognized.',
        );
      }

      stopwatch.stop();

      final DocumentPage page = DocumentPage(
        pageIndex: 0,
        width: pageWidth,
        height: pageHeight,
        blocks: List<DocumentBlock>.unmodifiable(blocks),
      );

      debugPrint(
        'Offline ONNX scan: ${blocks.length} blocks '
        '(${result.formulaCount} formulas, '
        '${result.needsReviewCount} flagged for review) in '
        '${stopwatch.elapsedMilliseconds} ms '
        '[layout ${result.layoutTimeMs} ms, OCR ${result.ocrTimeMs} ms, '
        'formulas ${result.formulaTimeMs} ms].',
      );

      return ScanDocumentResult(
        model: 'PP-DocLayoutV3+PP-OCRv6+PP-FormulaNet_plus-S+liblouis-3.38.0',
        pipelineVersion: pipelineVersion,
        device: 'mobile-cpu',
        pageCount: 1,
        processingTimeMs: stopwatch.elapsedMicroseconds / 1000,
        blocks: List<DocumentBlock>.unmodifiable(blocks),
        pages: <DocumentPage>[page],
      );
    } on PaddleOnnxNativeException catch (error, stackTrace) {
      debugPrint('Offline ONNX scan failed: ${error.message}');
      debugPrintStack(stackTrace: stackTrace);
      throw OfflineOcrException(messageFor(error, scanFailedMessage));
    } on OfflineOcrException {
      rethrow;
    } catch (error, stackTrace) {
      debugPrint('Offline scan or Braille translation failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      throw const OfflineOcrException(
        'Offline document recognition failed. Try scanning again with clearer '
        'lighting and keep the document in focus.',
      );
    } finally {
      if (stopwatch.isRunning) {
        stopwatch.stop();
      }

      if (uprightCopy != null) {
        try {
          await uprightCopy.delete();
        } catch (_) {
          // Temporary file; ignore cleanup failures.
        }
      }
    }
  }

  // Loads the models only once (Isang beses lang nilo-load)
  Future<void> _ensureModelsLoaded() {
    if (_modelsLoaded) {
      return Future<void>.value();
    }

    return _loading ??= _loadModels().whenComplete(() => _loading = null);
  }

  // Loads the ONNX models (Nilo-load ang ONNX models)
  Future<void> _loadModels() async {
    try {
      final Stopwatch stopwatch = Stopwatch()..start();
      final Map<String, dynamic> result = await _onnxService
          .initializeDocumentPipeline(threadCount: threadCount);
      stopwatch.stop();

      if (result['success'] != true) {
        throw const OfflineOcrException(modelsUnavailableMessage);
      }

      _modelsLoaded = true;

      debugPrint(
        'Offline models ready in ${stopwatch.elapsedMilliseconds} ms '
        '[OCR ${result['ocr_cold_load_time_ms']} ms, '
        'layout ${result['layout_cold_load_time_ms']} ms, '
        'formula ${result['formula_cold_load_time_ms']} ms].',
      );
    } on PaddleOnnxNativeException catch (error) {
      throw OfflineOcrException(messageFor(error, modelsUnavailableMessage));
    }
  }

  // Fixes a sideways photo (Inaayos ang nakatagilid na larawan)
  /// Camera photos often store rotation in EXIF instead of rotating pixels.
  /// The native models read raw pixels, so give them an upright copy when
  /// the photo is rotated. Returns null when no copy is needed.
  Future<File?> _uprightCopyIfRotated(File imageFile) async {
    try {
      final Uint8List bytes = await imageFile.readAsBytes();
      final img.ExifData? exif = img.decodeJpgExif(bytes);
      final int orientation = exif?.imageIfd.orientation ?? 1;

      if (orientation == 1) {
        return null;
      }

      final String outputPath =
          '${Directory.systemTemp.path}/tactilelens_offline_scan_'
          '${DateTime.now().microsecondsSinceEpoch}.jpg';

      final bool written = await compute(_writeUprightJpeg, <String, Object>{
        'bytes': bytes,
        'path': outputPath,
      });

      return written ? File(outputPath) : null;
    } catch (error) {
      // Not a JPEG or no EXIF: scan the original file.
      debugPrint('Offline scan: orientation check skipped ($error).');
      return null;
    }
  }

  static final RegExp _listItemStart = RegExp(
    r'^(?:\(?\d{1,3}[.)]|\(?[a-zA-Z][.)]|[•\-–*])\s',
  );

  static final RegExp _startsLowercase = RegExp(r'^[a-z]');

  // Joins broken lines into sentences (Pinagdudugtong ang putol na linya)
  /// Joins OCR lines into paragraphs:
  /// - "equa-" + "tion" -> "equation"
  /// - numbered or lettered items and bullets keep their own line
  /// - every other line break becomes a space
  String _reflowText(String content) {
    final List<String> lines = content
        .split('\n')
        .map((String line) => line.trim())
        .where((String line) => line.isNotEmpty)
        .toList(growable: false);

    if (lines.length < 2) {
      return content.trim();
    }

    String result = lines.first;

    for (int index = 1; index < lines.length; index++) {
      final String line = lines[index];

      if (_listItemStart.hasMatch(line)) {
        result = '$result\n$line';
      } else if (result.endsWith('-') && _startsLowercase.hasMatch(line)) {
        result = result.substring(0, result.length - 1) + line;
      } else {
        result = '$result $line';
      }
    }

    return result;
  }

  // Cleans the text (Nililinis ang text)
  String _normalizeContent(String content) {
    return content
        .replaceAll('−', '-')
        .replaceAll('–', '-')
        .replaceAll('—', '-')
        .trim();
  }

  // LaTeX -> readable math (LaTeX papuntang madaling basahin)
  String _readableFormula(String latex) {
    final String readable = MathTextFormatter.latexToReadable(latex);

    return readable.isNotEmpty
        ? readable
        : MathTextFormatter.ensureReadable(latex);
  }

  // Frees the models (Pinapalaya ang memory ng model)
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }

    _disposed = true;

    if (_modelsLoaded) {
      try {
        await _onnxService.releaseDocumentPipeline();
      } catch (error) {
        debugPrint('Unable to release the offline models: $error');
      }
    }

    _modelsLoaded = false;
  }
}

// Background job: saves the upright image (Sa background: sine-save ang tuwid na larawan)
/// Runs in a background isolate: decode, apply EXIF rotation, re-encode.
bool _writeUprightJpeg(Map<String, Object> job) {
  final img.Image? decoded = img.decodeImage(job['bytes']! as Uint8List);

  if (decoded == null) {
    return false;
  }

  final img.Image upright = img.bakeOrientation(decoded);

  File(
    job['path']! as String,
  ).writeAsBytesSync(img.encodeJpg(upright, quality: 95));

  return true;
}

// Offline scan error (Error ng offline scan)
class OfflineOcrException implements Exception {
  const OfflineOcrException(this.message);

  final String message;

  @override
  String toString() => message;
}
