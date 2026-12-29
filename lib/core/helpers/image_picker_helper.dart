import 'dart:io';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class ImagePickerHelper {
  static final ImagePicker _picker = ImagePicker();

  static Future<String?> pickAndCompressImage(ImageSource source) async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 90,
      );

      if (pickedFile == null) return null;

      final Directory appDir = await getApplicationDocumentsDirectory();
      final String filename =
          'ts_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final String targetPath = p.join(appDir.path, filename);

      final File? compressedFile = await compressFile(
        File(pickedFile.path),
        targetPath,
      );
      return compressedFile?.path ?? pickedFile.path;
    } catch (_) {
      return null;
    }
  }

  static Future<File?> compressFile(File file, String targetPath) async {
    try {
      final result = await FlutterImageCompress.compressAndGetFile(
        file.absolute.path,
        targetPath,
        minWidth: 1280,
        minHeight: 1280,
        quality: 90,
      );

      if (result == null) return null;
      return File(result.path);
    } catch (_) {
      return null;
    }
  }
}
