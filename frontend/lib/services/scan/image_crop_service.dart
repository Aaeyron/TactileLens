// GUIDE: Crops the photo to the area the user selected.
// TAGALOG: Pinuputol ang litrato sa piniling bahagi.

import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

class ImageCropService {
  static const String _croppedFilePrefix = 'tactilelens_document_crop';

  static const String _croppedFileExtension = 'png';

  // Crops and saves the new image (Pinuputol at sine-save)
  /// Crops [imageFile] to the region the user selected on the preview.
  ///
  /// The image is decoded only once, in a background isolate, so the
  /// processing animation keeps running.
  Future<File> cropPreviewRegion({
    required File imageFile,
    required Rect selectedRegion,
    required Size previewSize,
  }) async {
    if (!await imageFile.exists()) {
      throw const ImageCropException('The selected image could not be found.');
    }

    final Directory temporaryDirectory = await getTemporaryDirectory();

    final String uniqueIdentifier = DateTime.now().microsecondsSinceEpoch
        .toString();

    final String outputPath = <String>[
      temporaryDirectory.path,
      '$_croppedFilePrefix'
          '_$uniqueIdentifier'
          '.$_croppedFileExtension',
    ].join(Platform.pathSeparator);

    await compute(writePreviewCrop, (
      sourcePath: imageFile.path,
      outputPath: outputPath,
      selectedRegion: selectedRegion,
      previewSize: previewSize,
    ));

    final File croppedFile = File(outputPath);

    if (!await croppedFile.exists()) {
      throw const ImageCropException('The cropped image could not be saved.');
    }

    return croppedFile;
  }

  // Background job that does the cropping (Sa background ginagawa ang pagputol)
  /// Runs in a background isolate: decode, apply EXIF orientation, map the
  /// preview selection onto the image, crop, and save as PNG.
  @visibleForTesting
  static void writePreviewCrop(
    ({
      String sourcePath,
      String outputPath,
      Rect selectedRegion,
      Size previewSize,
    })
    job,
  ) {
    final img.Image? decodedImage = img.decodeImage(
      File(job.sourcePath).readAsBytesSync(),
    );

    if (decodedImage == null) {
      throw const ImageCropException(
        'The selected image could not be decoded.',
      );
    }

    /*
 * Camera PNG files contain no EXIF rotation, so this is a no-op
 * for captured images. Uploaded JPEG files may still contain EXIF
 * orientation, which must be converted into physical pixel rotation
 * before crop coordinates are applied.
 */
    final img.Image normalizedImage = img.bakeOrientation(decodedImage);

    final Rect cropRect = mapPreviewRegionToImage(
      selectedRegion: job.selectedRegion,
      previewSize: job.previewSize,
      imageSize: Size(
        normalizedImage.width.toDouble(),
        normalizedImage.height.toDouble(),
      ),
    );

    _validateCropRectangle(cropRect);

    final _CropBounds cropBounds = _calculateCropBounds(
      cropRect: cropRect,
      imageWidth: normalizedImage.width,
      imageHeight: normalizedImage.height,
    );

    final img.Image croppedImage = img.copyCrop(
      normalizedImage,
      x: cropBounds.left,
      y: cropBounds.top,
      width: cropBounds.width,
      height: cropBounds.height,
    );

    File(
      job.outputPath,
    ).writeAsBytesSync(img.encodePng(croppedImage), flush: true);
  }

  // Screen box -> photo pixels (Box sa screen papuntang pixel ng litrato)
  /// Maps a selection made on the cover-scaled preview back to image
  /// pixels. Keep this synchronized with ScanPreviewStyles.imageFit.
  static Rect mapPreviewRegionToImage({
    required Rect selectedRegion,
    required Size previewSize,
    required Size imageSize,
  }) {
    if (previewSize.isEmpty || imageSize.isEmpty) {
      throw const FormatException('Invalid image or preview dimensions.');
    }

    final double widthScale = previewSize.width / imageSize.width;

    final double heightScale = previewSize.height / imageSize.height;

    final double coverScale = widthScale > heightScale
        ? widthScale
        : heightScale;

    final Size displayedImageSize = Size(
      imageSize.width * coverScale,
      imageSize.height * coverScale,
    );

    final Offset displayedImageOffset = Offset(
      (previewSize.width - displayedImageSize.width) / 2,
      (previewSize.height - displayedImageSize.height) / 2,
    );

    final Rect previewBounds = Offset.zero & previewSize;

    final Rect clippedRegion = selectedRegion.intersect(previewBounds);

    if (clippedRegion.isEmpty) {
      throw const FormatException('The selected crop area is invalid.');
    }

    final double left =
        ((clippedRegion.left - displayedImageOffset.dx) / coverScale)
            .clamp(0.0, imageSize.width)
            .toDouble();

    final double top =
        ((clippedRegion.top - displayedImageOffset.dy) / coverScale)
            .clamp(0.0, imageSize.height)
            .toDouble();

    final double right =
        ((clippedRegion.right - displayedImageOffset.dx) / coverScale)
            .clamp(0.0, imageSize.width)
            .toDouble();

    final double bottom =
        ((clippedRegion.bottom - displayedImageOffset.dy) / coverScale)
            .clamp(0.0, imageSize.height)
            .toDouble();

    if (right <= left || bottom <= top) {
      throw const FormatException('The selected crop area is too small.');
    }

    return Rect.fromLTRB(
      left.roundToDouble(),
      top.roundToDouble(),
      right.roundToDouble(),
      bottom.roundToDouble(),
    );
  }

  // Photo pixels -> screen box (Pixel papuntang box sa screen)
  /// The inverse of [mapPreviewRegionToImage]: where an image region is
  /// drawn on a cover-scaled preview of [previewSize]. Used to keep the
  /// same part of the page selected when the preview changes shape (the
  /// phone was rotated). The result may extend past the preview; callers
  /// constrain it.
  static Rect mapImageRegionToPreview({
    required Rect imageRegion,
    required Size previewSize,
    required Size imageSize,
  }) {
    if (previewSize.isEmpty || imageSize.isEmpty) {
      throw const FormatException('Invalid image or preview dimensions.');
    }

    final double widthScale = previewSize.width / imageSize.width;
    final double heightScale = previewSize.height / imageSize.height;
    final double coverScale = widthScale > heightScale
        ? widthScale
        : heightScale;

    final Offset displayedImageOffset = Offset(
      (previewSize.width - imageSize.width * coverScale) / 2,
      (previewSize.height - imageSize.height * coverScale) / 2,
    );

    return Rect.fromLTRB(
      imageRegion.left * coverScale + displayedImageOffset.dx,
      imageRegion.top * coverScale + displayedImageOffset.dy,
      imageRegion.right * coverScale + displayedImageOffset.dx,
      imageRegion.bottom * coverScale + displayedImageOffset.dy,
    );
  }

  // Checks the box is valid (Sinusuri ang box)
  static void _validateCropRectangle(Rect cropRect) {
    final bool hasFiniteValues =
        cropRect.left.isFinite &&
        cropRect.top.isFinite &&
        cropRect.right.isFinite &&
        cropRect.bottom.isFinite;

    if (!hasFiniteValues || cropRect.width <= 0 || cropRect.height <= 0) {
      throw const ImageCropException('The selected crop area is invalid.');
    }
  }

  static _CropBounds _calculateCropBounds({
    required Rect cropRect,
    required int imageWidth,
    required int imageHeight,
  }) {
    if (imageWidth <= 0 || imageHeight <= 0) {
      throw const ImageCropException(
        'The selected image has invalid dimensions.',
      );
    }

    final int left = cropRect.left.floor().clamp(0, imageWidth - 1).toInt();

    final int top = cropRect.top.floor().clamp(0, imageHeight - 1).toInt();

    final int right = cropRect.right.ceil().clamp(left + 1, imageWidth).toInt();

    final int bottom = cropRect.bottom
        .ceil()
        .clamp(top + 1, imageHeight)
        .toInt();

    final int width = right - left;
    final int height = bottom - top;

    if (width <= 0 || height <= 0) {
      throw const ImageCropException(
        'The selected crop area is outside the image.',
      );
    }

    return _CropBounds(left: left, top: top, width: width, height: height);
  }
}

class _CropBounds {
  const _CropBounds({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final int left;
  final int top;
  final int width;
  final int height;
}

// Crop error (Error sa pagputol)
class ImageCropException implements Exception {
  const ImageCropException(this.message);

  final String message;

  @override
  String toString() => message;
}
