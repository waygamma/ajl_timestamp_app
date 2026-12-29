import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:permission_handler/permission_handler.dart';

class AppPermissionStatus {
  final bool camera;
  final bool location;
  final bool gallery;
  final bool notification;

  const AppPermissionStatus({
    required this.camera,
    required this.location,
    required this.gallery,
    required this.notification,
  });

  bool get allGranted => camera && location && gallery && notification;
}

class PermissionService {
  /// Request all required permissions cleanly on first launch.
  static Future<AppPermissionStatus> requestAllInitialPermissions() async {
    await [
      Permission.camera,
      Permission.locationWhenInUse,
      Permission.photos,
      Permission.notification,
    ].request();

    final bool hasGalAccess = await Gal.hasAccess(toAlbum: true);
    if (!hasGalAccess) {
      await Gal.requestAccess(toAlbum: true);
    }

    return getStatus();
  }

  /// Check current permission statuses for Android & iOS.
  static Future<AppPermissionStatus> getStatus() async {
    final bool camera = await Permission.camera.isGranted;
    final bool location = await Permission.locationWhenInUse.isGranted;
    final bool photos = await Permission.photos.isGranted ||
        await Permission.photos.isLimited ||
        await Gal.hasAccess(toAlbum: true);
    final bool notification = await Permission.notification.isGranted;

    return AppPermissionStatus(
      camera: camera,
      location: location,
      gallery: photos,
      notification: notification,
    );
  }

  /// Ensure camera (when taking photo) & gallery permissions are granted before capture.
  static Future<bool> ensureCapturePermissions(
    BuildContext context, {
    required bool needsCamera,
  }) async {
    if (needsCamera) {
      PermissionStatus camStatus = await Permission.camera.status;
      if (!camStatus.isGranted) {
        camStatus = await Permission.camera.request();
      }
      if (!camStatus.isGranted) {
        if (context.mounted) {
          await _showSettingsDialog(
            context,
            title: 'Izin Kamera Diperlukan',
            message:
                'Aplikasi memerlukan izin kamera untuk mengambil foto timestamp. Aktifkan izin Kamera di Pengaturan.',
          );
        }
        return false;
      }
    }

    bool hasGal = await Gal.hasAccess(toAlbum: true);
    if (!hasGal) {
      hasGal = await Gal.requestAccess(toAlbum: true);
    }
    if (!hasGal) {
      if (context.mounted) {
        await _showSettingsDialog(
          context,
          title: 'Izin Galeri Diperlukan',
          message:
              'Aplikasi memerlukan izin galeri/foto agar hasil foto timestamp langsung tersimpan ke galeri Anda.',
        );
      }
      return false;
    }

    return true;
  }

  static Future<void> _showSettingsDialog(
    BuildContext context, {
    required String title,
    required String message,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await openAppSettings();
            },
            child: const Text('Buka Pengaturan'),
          ),
        ],
      ),
    );
  }
}
