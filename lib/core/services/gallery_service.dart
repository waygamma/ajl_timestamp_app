import 'package:gal/gal.dart';

class GalleryService {
  static Future<bool> saveImageToGallery(String path) async {
    final bool hasAccess = await Gal.hasAccess(toAlbum: true);
    if (!hasAccess) {
      final bool granted = await Gal.requestAccess(toAlbum: true);
      if (!granted) {
        return false;
      }
    }

    await Gal.putImage(path, album: 'AJL Timestamp');
    return true;
  }
}
