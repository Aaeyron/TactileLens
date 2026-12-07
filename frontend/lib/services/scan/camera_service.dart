// GUIDE: Controls the phone camera: open, take photo, flash, focus.
// TAGALOG: Kumokontrol sa camera: buksan, kumuha ng litrato, flash, focus.

import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'image_orientation_service.dart';

// Camera helper (Katulong sa camera)
class CameraService {
  CameraService({
    @visibleForTesting Future<List<CameraDescription>> Function()? loadCameras,
    @visibleForTesting
    CameraController Function(CameraDescription camera)? createController,
  }) : _loadCameras = loadCameras ?? availableCameras,
       _createController = createController ?? _createDefaultController;

  /// Completes when the camera opened most recently (by any CameraService)
  /// has been closed. A new Scan screen opens the camera only after the
  /// previous one released it, even while that screen is still sliding out.
  static Future<void> _cameraReleased = Future<void>.value();

  final Future<List<CameraDescription>> Function() _loadCameras;
  final CameraController Function(CameraDescription camera) _createController;

  CameraController? _controller;

  /// Increases on every dispose, so an opening that finishes after its
  /// screen closed knows to close the camera again.
  int _generation = 0;

  Future<void>? _opening;
  int _openingGeneration = -1;

  /// Completed when the camera this service opened is closed.
  Completer<void>? _release;

  bool _isCapturing = false;

  static CameraController _createDefaultController(CameraDescription camera) {
    return CameraController(
      camera,
      ResolutionPreset.veryHigh,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
  }

  @visibleForTesting
  static void resetForTesting() {
    _cameraReleased = Future<void>.value();
  }

  CameraController? get controller => _controller;

  bool get isInitialized {
    return _controller?.value.isInitialized ?? false;
  }

  bool get isCapturing => _isCapturing;

  FlashMode get flashMode {
    return _controller?.value.flashMode ?? FlashMode.off;
  }

  // ============================================================
  // Initialize Camera
  // ============================================================

  // Opens the back camera (Binubuksan ang camera sa likod)
  Future<void> initialize() {
    if (isInitialized) {
      return Future<void>.value();
    }

    final Future<void>? opening = _opening;

    if (opening != null && _openingGeneration == _generation) {
      return opening;
    }

    _openingGeneration = _generation;

    return _opening = _open(_generation);
  }

  // Real opening steps (Mismong pagbukas)
  Future<void> _open(int generation) async {
    final Completer<void> release = Completer<void>();
    final Future<void> previousRelease = _cameraReleased;

    _release = release;
    _cameraReleased = release.future;

    CameraController? cameraController;
    bool opened = false;

    try {
      // Wait until a previous Scan screen has closed the camera.
      await previousRelease;

      if (generation != _generation) {
        return;
      }

      final List<CameraDescription> cameras = await _loadCameras();

      if (cameras.isEmpty) {
        throw CameraException(
          'camera_unavailable',
          'No camera is available on this device.',
        );
      }

      final CameraDescription rearCamera = cameras.firstWhere((
        CameraDescription camera,
      ) {
        return camera.lensDirection == CameraLensDirection.back;
      }, orElse: () => cameras.first);

      cameraController = _createController(rearCamera);

      await cameraController.initialize();
      await cameraController.setFlashMode(FlashMode.off);

      // The screen closed while the camera was opening: close it again.
      if (generation != _generation) {
        return;
      }

      _controller = cameraController;
      opened = true;
    } finally {
      if (!opened) {
        try {
          await cameraController?.dispose();
        } catch (error) {
          debugPrint('Unable to close the unused camera: $error');
        }

        if (identical(_release, release)) {
          _release = null;
        }

        release.complete();
      }
    }
  }

  // ============================================================
  // Capture Image
  // ============================================================

  // Takes a photo (Kumukuha ng litrato)
  Future<File> captureImage({required DeviceOrientation orientation}) async {
    final CameraController? cameraController = _controller;

    if (cameraController == null || !cameraController.value.isInitialized) {
      throw CameraException(
        'camera_not_initialized',
        'Camera is not initialized.',
      );
    }

    if (_isCapturing || cameraController.value.isTakingPicture) {
      throw CameraException(
        'capture_in_progress',
        'A picture is already being captured.',
      );
    }

    _isCapturing = true;

    try {
      await Future<void>.delayed(const Duration(milliseconds: 350));

      final DeviceOrientation deviceOrientation =
          cameraController.value.deviceOrientation;

      debugPrint('Requested capture layout: $orientation');

      debugPrint('Camera device orientation: $deviceOrientation');

      final XFile capturedImage = await cameraController.takePicture();

      final File originalFile = File(capturedImage.path);

      if (!await originalFile.exists()) {
        throw CameraException(
          'capture_file_missing',
          'The captured image could not be found.',
        );
      }

      return _normalizeCapturedImage(
        imageFile: originalFile,
        captureOrientation: orientation,
      );
    } finally {
      _isCapturing = false;
    }
  }

  // ============================================================
  // Normalize Captured Orientation
  // ============================================================

  // Fixes rotation of the photo (Inaayos ang ikot ng litrato)
  /// The shared orientation step (also used for gallery images): EXIF
  /// applied and removed, and the camera rules for a phone held sideways
  /// or upside-down; saved as a metadata-free PNG. Runs off the UI isolate.
  Future<File> _normalizeCapturedImage({
    required File imageFile,
    required DeviceOrientation captureOrientation,
  }) async {
    final String? normalizedPath =
        await compute(ImageOrientationService.writeNormalized, (
          sourcePath: imageFile.path,
          outputDirectory: imageFile.parent.path,
          capturedIn: captureOrientation,
        ));

    if (normalizedPath == null) {
      throw CameraException(
        'capture_decode_failed',
        'The captured image could not be decoded.',
      );
    }

    final File normalizedFile = File(normalizedPath);

    if (!await normalizedFile.exists()) {
      throw CameraException(
        'normalized_capture_missing',
        'The normalized captured image could not be saved.',
      );
    }

    return normalizedFile;
  }

  // ============================================================
  // Flash
  // ============================================================

  // Flash on/off (Bukas/sara ang flash)
  Future<void> toggleFlash() async {
    final CameraController? cameraController = _controller;

    if (cameraController == null ||
        !cameraController.value.isInitialized ||
        _isCapturing) {
      return;
    }

    final FlashMode nextFlashMode =
        cameraController.value.flashMode == FlashMode.off
        ? FlashMode.torch
        : FlashMode.off;

    await cameraController.setFlashMode(nextFlashMode);
  }

  // ============================================================
  // Tap to Focus
  // ============================================================

  // Tap to focus (Pindutin para mag-focus)
  Future<void> focusOnPoint(Offset point, Size previewSize) async {
    final CameraController? cameraController = _controller;

    if (cameraController == null ||
        !cameraController.value.isInitialized ||
        _isCapturing ||
        previewSize.isEmpty) {
      return;
    }

    final double normalizedX = (point.dx / previewSize.width)
        .clamp(0.0, 1.0)
        .toDouble();

    final double normalizedY = (point.dy / previewSize.height)
        .clamp(0.0, 1.0)
        .toDouble();

    final Offset focusPoint = Offset(normalizedX, normalizedY);

    if (cameraController.value.focusPointSupported) {
      await cameraController.setFocusPoint(focusPoint);
    }

    if (cameraController.value.exposurePointSupported) {
      await cameraController.setExposurePoint(focusPoint);
    }
  }

  // ============================================================
  // Dispose Camera
  // ============================================================

  // Closes the camera (Isinasara ang camera)
  Future<void> dispose() async {
    final CameraController? cameraController = _controller;

    _generation++;
    _controller = null;
    _isCapturing = false;

    if (cameraController == null) {
      // Nothing is open. If the camera is still opening, that opening
      // closes and releases it once it sees the new generation.
      return;
    }

    final Completer<void>? release = _release;
    _release = null;

    try {
      if (cameraController.value.isInitialized &&
          cameraController.value.flashMode == FlashMode.torch) {
        try {
          await cameraController.setFlashMode(FlashMode.off);
        } catch (error) {
          debugPrint('Unable to disable the camera flash: $error');
        }
      }

      await cameraController.dispose();
    } finally {
      release?.complete();
    }
  }
}
