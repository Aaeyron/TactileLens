// GUIDE: Main scan service: sends the photo to the server (online) or reads it on the phone (offline).
// TAGALOG: Pangunahing scan service: ipinapadala sa server (online) o binabasa sa phone (offline).

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import '../../models/ai/scan_document_result.dart';
import '../../models/ai/scan_processing_mode.dart';
import '../../models/ai/scan_stage.dart';
import '../../utils/session_manager.dart';
import 'offline_ocr_service.dart';
import 'paddle_onnx_native_service.dart';

// Picks online or offline scanning (Pumipili ng online o offline na scan)
class AIService {
  AIService({
    http.Client? client,
    OfflineOcrService? offlineOcrService,
    String? baseUrl,
    String? scanMode,
    this.requestTimeout = const Duration(minutes: 3),
  }) : _client = client ?? http.Client(),
       _offlineOcrService = offlineOcrService ?? OfflineOcrService(),
       _baseUrl = _normalizeBaseUrl(baseUrl ?? _configuredBaseUrl),
       _scanMode = _normalizeScanMode(scanMode ?? _configuredScanMode) {
    _offlineOcrService.onStage = (ScanStage step) => stage.value = step;
  }

  static const String _configuredBaseUrl = String.fromEnvironment(
    'AI_BASE_URL',
    defaultValue: 'http://10.0.2.2:5000',
  );

  /// Supported modes:
  ///
  /// offline:
  /// Always use the bundled on-device text recognizer.
  ///
  /// hybrid:
  /// Try PaddleOCR-VL first and use offline OCR if the server
  /// cannot be reached.
  ///
  /// remote:
  /// Require PaddleOCR-VL and report connection failures.
  ///
  /// session (the default, and what the Scan screen uses):
  /// Guests scan on the device only. Signed-in users scan online only; a
  /// failed online scan is reported, never moved to the device.
  static const String _configuredScanMode = String.fromEnvironment(
    'AI_SCAN_MODE',
    defaultValue: 'session',
  );

  /// Longest side, in pixels, of an image sent for an online scan.
  ///
  /// Matches the AI service's default cap (DEFAULT_MAX_IMAGE_DIMENSION /
  /// PADDLEOCR_MAX_IMAGE_DIMENSION in ai_service/services/ocr/
  /// paddleocr_vl_service.py), which scales every image to this size
  /// before OCR anyway; online_upload_cap_test.dart checks they match.
  /// Larger photos are scaled down here so they upload faster and use
  /// less memory; on-device scans are never scaled.
  static const int onlineUploadMaxDimension = 2000;

  static const String offlineMode = 'offline';
  static const String hybridMode = 'hybrid';
  static const String remoteMode = 'remote';
  static const String sessionMode = 'session';

  final http.Client _client;
  final OfflineOcrService _offlineOcrService;
  final String _baseUrl;
  final String _scanMode;
  final Duration requestTimeout;

  /// The real step the current scan is in, or null before the first one.
  /// The Scan screen shows it under the Braille cells.
  final ValueNotifier<ScanStage?> stage = ValueNotifier<ScanStage?>(null);

  bool _disposed = false;

  // Main scan call used by the Scan screen (Pangunahing tawag ng Scan screen)
  /// Scans [imageFile]: online for signed-in teachers, on the device for
  /// guests, never both. Each call is one scan the teacher started, sent to
  /// the server at most once with its own Idempotency-Key.
  Future<ScanDocumentResult> scanDocument(File imageFile) async {
    _ensureAvailable();
    stage.value = null;

    if (!await imageFile.exists()) {
      throw const AIServiceException('The selected image could not be found.');
    }

    String effectiveMode = _scanMode;

    // Guests always scan on the device, whatever mode the app was built
    // with (AI_SCAN_MODE) or asked for: a guest scan never uses the network.
    if (await SessionManager.isGuest()) {
      effectiveMode = offlineMode;
    } else if (effectiveMode == sessionMode) {
      if (await SessionManager.isLoggedIn()) {
        effectiveMode = remoteMode;
      } else {
        throw const AIServiceException(
          'Please sign in or enter Guest Mode before scanning.',
        );
      }
    }

    _ensureAvailable();

    debugPrint('OCR selected mode: $effectiveMode');

    if (effectiveMode == offlineMode) {
      return _scanOffline(imageFile);
    }

    try {
      return await _scanRemotely(imageFile);
    } on AIServiceConnectionException catch (error) {
      if (effectiveMode != hybridMode) {
        rethrow;
      }

      debugPrint(
        'PaddleOCR-VL is unavailable. '
        'Using offline OCR instead: ${error.message}',
      );

      // Marked, so the app tells the teacher this was not an online scan.
      final ScanDocumentResult result = await _scanOffline(imageFile);

      return result.withProcessingMode(
        ScanProcessingMode.onDevice,
        fellBackFromOnline: true,
      );
    }
  }

  // Checks if offline models are on the phone (Sinusuri kung nasa phone ang offline model)
  /// Quick check of the on-device models (see [OfflineOcrService.checkModels]).
  Future<OfflineModelStatus?> checkOnDeviceModels() {
    return _offlineOcrService.checkModels();
  }

  // Scans on the phone, no internet (Scan sa phone, walang internet)
  Future<ScanDocumentResult> _scanOffline(File imageFile) async {
    debugPrint('Using bundled offline text recognition.');

    try {
      final ScanDocumentResult result = await _offlineOcrService.scanDocument(
        imageFile,
      );

      return result.withProcessingMode(ScanProcessingMode.onDevice);
    } on OfflineOcrException catch (error) {
      throw AIServiceException(error.message);
    }
  }

  static final Random _keyRandom = Random.secure();

  // New random key so a retry is not counted twice (Bagong random key para hindi madoble)
  /// A new random key for one scan, so a repeated request gets the saved
  /// answer instead of starting a second online job.
  static String newIdempotencyKey() {
    return List<String>.generate(
      16,
      (_) => _keyRandom.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  // Scans on the server (Scan sa server)
  Future<ScanDocumentResult> _scanRemotely(File imageFile) async {
    stage.value = ScanStage.readingOnline;
    final int imageSize = await imageFile.length();

    debugPrint(
      'Sending scan to PaddleOCR-VL: '
      '${imageFile.path} (${_formatBytes(imageSize)})',
    );

    final Uri uri = Uri.parse('$_baseUrl/api/scan-document');

    debugPrint('AI endpoint: $uri');

    final String? token = await SessionManager.getAccessToken();

    if (token == null || token.isEmpty) {
      throw const AIServiceException(
        'Your session has expired. Please sign in again to use online scanning.',
      );
    }

    final File upload = await capForOnlineUpload(imageFile);

    try {
      // Sent once, never retried: after a 502/503, or a connection that
      // drops mid-request, the image may already have reached the hosted
      // OCR service, and sending it again would start a second job.
      final ScanDocumentResult result = await _sendScanRequest(
        uri,
        token,
        upload,
        newIdempotencyKey(),
      );

      return result.withProcessingMode(ScanProcessingMode.online);
    } finally {
      if (upload.path != imageFile.path) {
        try {
          await upload.delete();
        } catch (_) {
          // A temporary file; ignore cleanup failures.
        }
      }
    }
  }

  // Makes the photo smaller before upload (Pinapaliit ang larawan bago i-upload)
  /// [imageFile] scaled so its longest side is at most
  /// [onlineUploadMaxDimension], as a lossless PNG in a temporary file, or
  /// [imageFile] itself when it is already within the cap or cannot be
  /// decoded (the server then checks it as before).
  static Future<File> capForOnlineUpload(File imageFile) async {
    final String? cappedPath = await compute(_writeCappedUpload, (
      sourcePath: imageFile.path,
      outputPath:
          '${Directory.systemTemp.path}${Platform.pathSeparator}'
          'tactilelens_upload_${DateTime.now().microsecondsSinceEpoch}.png',
      maxDimension: onlineUploadMaxDimension,
    ));

    return cappedPath == null ? imageFile : File(cappedPath);
  }

  // Sends the photo and reads the reply (Ipinapadala ang larawan at binabasa ang sagot)
  Future<ScanDocumentResult> _sendScanRequest(
    Uri uri,
    String token,
    File imageFile,
    String idempotencyKey,
  ) async {
    final Stopwatch stopwatch = Stopwatch()..start();

    try {
      final http.MultipartRequest request = http.MultipartRequest('POST', uri)
        ..headers['Authorization'] = 'Bearer $token'
        ..headers['Idempotency-Key'] = idempotencyKey
        ..files.add(await http.MultipartFile.fromPath('image', imageFile.path));

      final http.StreamedResponse streamedResponse = await _client
          .send(request)
          .timeout(requestTimeout);

      final http.Response response = await http.Response.fromStream(
        streamedResponse,
      );

      final Map<String, dynamic>? payload = _tryDecodePayload(response.body);

      if (response.statusCode == 401) {
        throw const AIServiceException(
          'Your session has expired. Please sign in again to use online scanning.',
          statusCode: 401,
        );
      }

      // Node returns 502-504 when the AI server behind it is unreachable.
      // Treat these as connection errors so hybrid mode can fall back.
      if (response.statusCode == 504) {
        throw AIServiceException(
          _readErrorMessage(payload) ??
              'The AI service did not respond in time.',
          code: _readCode(payload),
          statusCode: 504,
          fallbackRecommended: _readFallback(payload, defaultValue: true),
        );
      }

      if (response.statusCode == 502 || response.statusCode == 503) {
        throw AIServiceConnectionException(
          _readErrorMessage(payload) ?? 'The AI service is unavailable.',
          code: _readCode(payload),
          statusCode: response.statusCode,
          fallbackRecommended: _readFallback(payload, defaultValue: true),
        );
      }

      // 409 (a scan is already running), 429 (scan limits) and anything
      // else the server refused.
      if (response.statusCode >= 400) {
        throw AIServiceException(
          _readErrorMessage(payload) ?? 'The document could not be scanned.',
          code: _readCode(payload),
          statusCode: response.statusCode,
          fallbackRecommended: _readFallback(
            payload,
            defaultValue: response.statusCode >= 500,
          ),
          retryAfter: _readRetryAfter(response, payload),
        );
      }

      if (payload == null) {
        throw const AIServiceException('The AI service returned invalid data.');
      }

      debugPrint(
        'PaddleOCR-VL scan completed in '
        '${stopwatch.elapsed.inSeconds} seconds.',
      );

      return ScanDocumentResult.fromJson(payload);
    } on TimeoutException {
      debugPrint(
        'AI scan timed out after '
        '${requestTimeout.inMinutes} minutes.',
      );

      // The server may still be working on it, so it is not sent again;
      // scanning on the device is safe.
      throw const AIServiceException(
        'This scan took too long. Try again with a clearer photo.',
        code: 'app_timeout',
        fallbackRecommended: true,
      );
    } on SocketException catch (error) {
      debugPrint('AI socket connection failed: $error');

      throw const AIServiceConnectionException(
        'Unable to reach the PaddleOCR-VL service.',
      );
    } on http.ClientException catch (error) {
      debugPrint('AI client connection failed: $error');

      throw const AIServiceConnectionException(
        'Unable to reach the scanning service. Check your connection and try again.',
      );
    } on FileSystemException {
      throw const AIServiceException('The selected image could not be read.');
    } on AIServiceException {
      rethrow;
    } catch (error, stackTrace) {
      debugPrint('Unexpected PaddleOCR-VL error: $error');

      debugPrintStack(stackTrace: stackTrace);

      throw const AIServiceException(
        'An unexpected error occurred while scanning the document.',
      );
    } finally {
      stopwatch.stop();
    }
  }

  // Helpers below read the server reply (Mga katulong sa pagbasa ng sagot ng server)
  Map<String, dynamic>? _tryDecodePayload(String responseBody) {
    if (responseBody.trim().isEmpty) {
      return null;
    }

    try {
      final dynamic decoded = jsonDecode(responseBody);

      if (decoded is! Map) {
        return null;
      }

      return Map<String, dynamic>.from(decoded);
    } on FormatException {
      return null;
    }
  }

  String? _readCode(Map<String, dynamic>? payload) {
    final dynamic code = payload?['code'];

    return code is String && code.isNotEmpty ? code : null;
  }

  bool _readFallback(
    Map<String, dynamic>? payload, {
    required bool defaultValue,
  }) {
    final dynamic value = payload?['fallback_recommended'];

    return value is bool ? value : defaultValue;
  }

  Duration? _readRetryAfter(
    http.Response response,
    Map<String, dynamic>? payload,
  ) {
    final dynamic fromBody = payload?['retry_after_seconds'];
    final int? seconds = fromBody is num
        ? fromBody.toInt()
        : int.tryParse(response.headers['retry-after'] ?? '');

    return seconds != null && seconds > 0 ? Duration(seconds: seconds) : null;
  }

  String? _readErrorMessage(Map<String, dynamic>? payload) {
    if (payload == null) {
      return null;
    }

    final dynamic detail = payload['detail'];
    final dynamic message = payload['message'];
    final dynamic error = payload['error'];

    if (detail is String && detail.trim().isNotEmpty) {
      return detail.trim();
    }

    if (message is String && message.trim().isNotEmpty) {
      return message.trim();
    }

    if (error is String && error.trim().isNotEmpty) {
      return error.trim();
    }

    return null;
  }

  // Stops if the service was closed (Hihinto kapag sarado na)
  void _ensureAvailable() {
    if (_disposed) {
      throw const AIServiceException(
        'The scanning service is no longer available.',
      );
    }
  }

  // Cleans the scan mode text (Nililinis ang mode)
  static String _normalizeScanMode(String value) {
    final String normalized = value.trim().toLowerCase();

    switch (normalized) {
      case sessionMode:
      case offlineMode:
      case hybridMode:
      case remoteMode:
        return normalized;
      default:
        throw ArgumentError.value(
          value,
          'scanMode',
          'Expected session, offline, hybrid, or remote.',
        );
    }
  }

  // Removes the last / of the URL (Tinatanggal ang / sa dulo)
  static String _normalizeBaseUrl(String value) {
    final String normalized = value.trim();

    if (normalized.endsWith('/')) {
      return normalized.substring(0, normalized.length - 1);
    }

    return normalized;
  }

  // Shows bytes as KB/MB (Ipinapakita bilang KB/MB)
  static String _formatBytes(int bytes) {
    const int megabyte = 1024 * 1024;

    if (bytes >= megabyte) {
      return '${(bytes / megabyte).toStringAsFixed(1)} MB';
    }

    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }

  // Closes the network client (Isinasara ang network client)
  void dispose() {
    if (_disposed) {
      return;
    }

    _disposed = true;
    _client.close();
    stage.dispose();

    unawaited(_offlineOcrService.dispose());
  }
}

// Runs in background: resizes the image file (Sa background: pinapaliit ang larawan)
/// Runs in a background isolate. Writes the scaled image and returns its
/// path, or null when no scaling is needed or the image cannot be read.
String? _writeCappedUpload(
  ({String sourcePath, String outputPath, int maxDimension}) job,
) {
  final img.Image? decoded;

  try {
    decoded = img.decodeImage(File(job.sourcePath).readAsBytesSync());
  } catch (_) {
    return null;
  }

  if (decoded == null ||
      max(decoded.width, decoded.height) <= job.maxDimension) {
    return null;
  }

  final img.Image scaled = decoded.width >= decoded.height
      ? img.copyResize(
          decoded,
          width: job.maxDimension,
          interpolation: img.Interpolation.cubic,
        )
      : img.copyResize(
          decoded,
          height: job.maxDimension,
          interpolation: img.Interpolation.cubic,
        );

  File(job.outputPath).writeAsBytesSync(img.encodePng(scaled), flush: true);

  return job.outputPath;
}

// Scan error with a code (Error ng scan na may code)
class AIServiceException implements Exception {
  const AIServiceException(
    this.message, {
    this.code,
    this.statusCode,
    this.fallbackRecommended = false,
    this.retryAfter,
  });

  final String message;

  /// The server's error code, such as hosted_ocr_quota, scan_hourly_limit
  /// or scan_in_progress. Null for errors raised in the app.
  final String? code;

  final int? statusCode;

  /// True when scanning this page on the device is worth offering.
  final bool fallbackRecommended;

  /// How long until online scanning is allowed again (scan limits).
  final Duration? retryAfter;

  bool get isScanInProgress => code == 'scan_in_progress';

  bool get isScanLimit =>
      code == 'scan_hourly_limit' || code == 'scan_daily_limit';

  @override
  String toString() => message;
}

// No internet / server not reached (Walang internet o hindi maabot ang server)
/// The server could not be reached, or answered 502/503.
class AIServiceConnectionException extends AIServiceException {
  const AIServiceConnectionException(
    super.message, {
    super.code,
    super.statusCode,
    super.fallbackRecommended = true,
  });
}
