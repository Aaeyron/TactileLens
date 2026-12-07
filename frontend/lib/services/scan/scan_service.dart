// GUIDE: Lets the user pick an image file to scan.
// TAGALOG: Pumili ng larawan na i-scan.

import 'dart:io';

import 'package:file_picker/file_picker.dart';

class ScanService {
  ScanService();

  // Opens the file picker (Binubuksan ang file picker)
  Future<File?> pickFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: <String>['jpg', 'jpeg', 'png'],
    );

    if (result == null) {
      return null;
    }

    final path = result.files.single.path;

    if (path == null) {
      return null;
    }

    return File(path);
  }
}
