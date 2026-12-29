import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

class LocationService {
  static Position? _cachedPosition;

  static Position? get cachedPosition => _cachedPosition;

  /// Pre-fetch and cache location when app opens for instant photo watermarking.
  static Future<Position?> prefetchLocation() async {
    try {
      final Position? lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null) {
        _cachedPosition = lastKnown;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse) {
        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 4),
        );
        _cachedPosition = position;
        return position;
      }
    } catch (e) {
      debugPrint('LocationService prefetch error: $e');
    }
    return _cachedPosition;
  }

  /// Get position immediately from cache or last known GPS fix.
  static Future<Position?> getInstantPosition() async {
    if (_cachedPosition != null) {
      return _cachedPosition;
    }

    try {
      final Position? lastKnown = await Geolocator.getLastKnownPosition();
      if (lastKnown != null) {
        _cachedPosition = lastKnown;
        return lastKnown;
      }
    } catch (_) {}

    return prefetchLocation();
  }
}
