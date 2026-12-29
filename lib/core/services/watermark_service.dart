import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'location_service.dart';

class WatermarkResult {
  final String filePath;
  final String originalPath;
  final String label;
  final DateTime capturedAt;
  final String timeText;
  final String gpsText;
  final double? latitude;
  final double? longitude;

  const WatermarkResult({
    required this.filePath,
    required this.originalPath,
    required this.label,
    required this.capturedAt,
    required this.timeText,
    required this.gpsText,
    this.latitude,
    this.longitude,
  });
}

class WatermarkService {
  static Future<WatermarkResult> applyTimestampWatermark(
    String originalImagePath, {
    String label = 'AJL - TIMESTAMP',
    DateTime? customDateTime,
    double? latitude,
    double? longitude,
  }) async {
    double? lat = latitude;
    double? lng = longitude;

    if (lat == null || lng == null) {
      final Position? position = await LocationService.getInstantPosition();
      lat = position?.latitude;
      lng = position?.longitude;
    }

    final DateTime targetTime = (customDateTime ?? DateTime.now()).toLocal();
    final String nowStr = DateFormat('yyyy-MM-dd HH:mm:ss').format(targetTime);
    final String gpsStr = (lat != null && lng != null)
        ? 'GPS: ${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}'
        : 'GPS: Tidak tersedia';
    final String cleanLabel = label.trim().isEmpty
        ? 'AJL - TIMESTAMP'
        : label.trim().toUpperCase();
    final String timeLine = 'WAKTU: $nowStr WIB';

    String outputPath = originalImagePath;

    try {
      final bytes = await File(originalImagePath).readAsBytes();
      final img.Image? originalImage = img.decodeImage(bytes);
      if (originalImage == null) {
        return WatermarkResult(
          filePath: originalImagePath,
          originalPath: originalImagePath,
          label: cleanLabel,
          capturedAt: targetTime,
          timeText: timeLine,
          gpsText: gpsStr,
          latitude: lat,
          longitude: lng,
        );
      }

      img.Image? logoImage;
      try {
        final ByteData logoData = await rootBundle.load(
          'assets/images/ajl-warehouse.png',
        );
        logoImage = img.decodeImage(logoData.buffer.asUint8List());
      } catch (e) {
        debugPrint('Error loading logo asset: $e');
      }

      img.fillRect(
        originalImage,
        x1: 0,
        y1: originalImage.height - 150,
        x2: originalImage.width,
        y2: originalImage.height,
        color: img.ColorRgba8(0, 0, 0, 160),
      );

      if (logoImage != null) {
        final whiteCircle = img.Image(width: 100, height: 100, numChannels: 4);
        whiteCircle.clear(img.ColorRgba8(0, 0, 0, 0));
        img.fillCircle(
          whiteCircle,
          x: 50,
          y: 50,
          radius: 50,
          color: img.ColorRgb8(255, 255, 255),
        );

        final resizedLogo = img.copyResize(logoImage, width: 80, height: 80);
        img.compositeImage(whiteCircle, resizedLogo, dstX: 10, dstY: 10);

        img.compositeImage(
          originalImage,
          whiteCircle,
          dstX: 20,
          dstY: originalImage.height - 125,
        );
      }

      final int textStartX = logoImage != null ? 140 : 20;

      img.drawString(
        originalImage,
        cleanLabel,
        font: img.arial24,
        x: textStartX,
        y: originalImage.height - 130,
        color: img.ColorRgb8(255, 255, 255),
      );

      img.drawString(
        originalImage,
        timeLine,
        font: img.arial24,
        x: textStartX,
        y: originalImage.height - 95,
        color: img.ColorRgb8(255, 255, 255),
      );

      img.drawString(
        originalImage,
        gpsStr,
        font: img.arial24,
        x: textStartX,
        y: originalImage.height - 60,
        color: img.ColorRgb8(255, 255, 255),
      );

      final Directory appDir = await getApplicationDocumentsDirectory();
      outputPath = p.join(
        appDir.path,
        'ts_stamped_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      final stampedBytes = img.encodeJpg(originalImage, quality: 95);
      await File(outputPath).writeAsBytes(stampedBytes);
    } catch (e) {
      debugPrint('Error applying watermark: $e');
    }

    return WatermarkResult(
      filePath: outputPath,
      originalPath: originalImagePath,
      label: cleanLabel,
      capturedAt: targetTime,
      timeText: timeLine,
      gpsText: gpsStr,
      latitude: lat,
      longitude: lng,
    );
  }
}
