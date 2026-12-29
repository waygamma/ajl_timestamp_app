import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:ajl_timestamp_app/core/helpers/image_picker_helper.dart';
import 'package:ajl_timestamp_app/core/services/gallery_service.dart';
import 'package:ajl_timestamp_app/core/services/location_service.dart';
import 'package:ajl_timestamp_app/core/services/notification_service.dart';
import 'package:ajl_timestamp_app/core/services/permission_service.dart';
import 'package:ajl_timestamp_app/core/services/watermark_service.dart';

class TimestampHomePage extends StatefulWidget {
  const TimestampHomePage({super.key});

  @override
  State<TimestampHomePage> createState() => _TimestampHomePageState();
}

class _TimestampHomePageState extends State<TimestampHomePage> {
  final TextEditingController _labelController = TextEditingController(
    text: 'AJL - TIMESTAMP',
  );
  final List<WatermarkResult> _capturedPhotos = [];

  Position? _currentPosition;
  AppPermissionStatus? _permissionStatus;
  bool _isRefreshingLocation = false;
  bool _isProcessing = false;
  DateTime _now = DateTime.now();
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _initPermissionsAndLocation();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _labelController.dispose();
    super.dispose();
  }

  Future<void> _initPermissionsAndLocation() async {
    final status = await PermissionService.requestAllInitialPermissions();
    if (mounted) {
      setState(() => _permissionStatus = status);
    }
    await _initLocation();
  }

  Future<void> _initLocation() async {
    setState(() => _isRefreshingLocation = true);
    final pos = await LocationService.prefetchLocation();
    final status = await PermissionService.getStatus();
    if (mounted) {
      setState(() {
        _currentPosition = pos;
        _permissionStatus = status;
        _isRefreshingLocation = false;
      });
    }
  }

  Future<void> _captureAndSave(ImageSource source) async {
    if (_isProcessing) return;

    final bool hasPerms = await PermissionService.ensureCapturePermissions(
      context,
      needsCamera: source == ImageSource.camera,
    );
    if (!hasPerms) return;

    setState(() => _isProcessing = true);

    try {
      final String? localPath = await ImagePickerHelper.pickAndCompressImage(
        source,
      );
      if (localPath == null) {
        if (mounted) setState(() => _isProcessing = false);
        return;
      }

      final WatermarkResult stamped =
          await WatermarkService.applyTimestampWatermark(
            localPath,
            label: _labelController.text,
          );

      final bool saved = await GalleryService.saveImageToGallery(
        stamped.filePath,
      );

      if (saved) {
        await NotificationService.showSavedPhotoNotification(
          label: stamped.label,
          timeText: stamped.timeText,
          gpsText: stamped.gpsText,
        );
      }

      if (!mounted) return;

      setState(() {
        _capturedPhotos.insert(0, stamped);
        _currentPosition = LocationService.cachedPosition ?? _currentPosition;
        _isProcessing = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            saved
                ? 'Foto timestamp berhasil disimpan ke Galeri!'
                : 'Izin akses galeri ditolak. Foto hanya tersimpan di aplikasi.',
          ),
          backgroundColor:
              saved ? Colors.green.shade700 : Colors.orange.shade800,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal memproses foto: $e'),
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _showPermissionsDialog() async {
    final status = await PermissionService.getStatus();
    if (!mounted) return;
    setState(() => _permissionStatus = status);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Status Izin Aplikasi'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _permissionRow('Kamera', status.camera),
            _permissionRow('Lokasi / GPS', status.location),
            _permissionRow('Galeri / Foto', status.gallery),
            _permissionRow('Notifikasi', status.notification),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
          if (!status.allGranted)
            ElevatedButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await openAppSettings();
              },
              child: const Text('Pengaturan'),
            ),
        ],
      ),
    );
  }

  Widget _permissionRow(String name, bool granted) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(
            granted ? Icons.check_circle : Icons.error_outline,
            color: granted ? Colors.green : Colors.orange,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(name)),
          Text(
            granted ? 'Aktif' : 'Belum diizinkan',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: granted ? Colors.green.shade700 : Colors.orange.shade800,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editPhotoTimestamp(int index) async {
    final WatermarkResult item = _capturedPhotos[index];
    DateTime selectedDateTime = item.capturedAt;

    final DateTime? updated = await showDialog<DateTime>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final String dateStr = DateFormat('dd MMM yyyy').format(selectedDateTime);
          final String timeStr = DateFormat('HH:mm').format(selectedDateTime);
          final String secStr =
              selectedDateTime.second.toString().padLeft(2, '0');

          return AlertDialog(
            title: const Text('Edit Waktu & Jam Foto'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_today),
                  title: const Text('Tanggal'),
                  subtitle: Text(dateStr),
                  trailing: const Icon(Icons.edit, size: 18),
                  onTap: () async {
                    final DateTime? picked = await showDatePicker(
                      context: ctx,
                      initialDate: selectedDateTime,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) {
                      setDialogState(() {
                        selectedDateTime = DateTime(
                          picked.year,
                          picked.month,
                          picked.day,
                          selectedDateTime.hour,
                          selectedDateTime.minute,
                          selectedDateTime.second,
                        );
                      });
                    }
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.access_time),
                  title: const Text('Jam & Menit'),
                  subtitle: Text('$timeStr:$secStr WIB'),
                  trailing: const Icon(Icons.edit, size: 18),
                  onTap: () async {
                    final TimeOfDay? picked = await showTimePicker(
                      context: ctx,
                      initialTime: TimeOfDay.fromDateTime(selectedDateTime),
                    );
                    if (picked != null) {
                      setDialogState(() {
                        selectedDateTime = DateTime(
                          selectedDateTime.year,
                          selectedDateTime.month,
                          selectedDateTime.day,
                          picked.hour,
                          picked.minute,
                          selectedDateTime.second,
                        );
                      });
                    }
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('Detik:', style: TextStyle(fontSize: 13)),
                    const SizedBox(width: 12),
                    DropdownButton<int>(
                      value: selectedDateTime.second,
                      items: List.generate(
                        60,
                        (s) => DropdownMenuItem(
                          value: s,
                          child: Text(s.toString().padLeft(2, '0')),
                        ),
                      ),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() {
                            selectedDateTime = DateTime(
                              selectedDateTime.year,
                              selectedDateTime.month,
                              selectedDateTime.day,
                              selectedDateTime.hour,
                              selectedDateTime.minute,
                              val,
                            );
                          });
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Batal'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(selectedDateTime),
                child: const Text('Simpan ke Galeri'),
              ),
            ],
          );
        },
      ),
    );

    if (updated == null || !mounted) return;

    setState(() => _isProcessing = true);

    try {
      final WatermarkResult reStamped =
          await WatermarkService.applyTimestampWatermark(
            item.originalPath,
            label: item.label,
            customDateTime: updated,
            latitude: item.latitude,
            longitude: item.longitude,
          );

      final bool saved = await GalleryService.saveImageToGallery(
        reStamped.filePath,
      );

      if (saved) {
        await NotificationService.showSavedPhotoNotification(
          label: reStamped.label,
          timeText: reStamped.timeText,
          gpsText: reStamped.gpsText,
        );
      }

      if (!mounted) return;

      setState(() {
        _capturedPhotos[index] = reStamped;
        _isProcessing = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            saved
                ? 'Waktu foto berhasil diubah & disimpan ke Galeri!'
                : 'Waktu foto diubah, tetapi izin galeri ditolak.',
          ),
          backgroundColor:
              saved ? Colors.green.shade700 : Colors.orange.shade800,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengubah waktu foto: $e'),
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _openPreview(WatermarkResult item, int index) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              title: Text(item.label, style: const TextStyle(fontSize: 15)),
              actions: [
                IconButton(
                  icon: const Icon(Icons.edit_calendar_outlined),
                  tooltip: 'Edit Waktu & Jam',
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _editPhotoTimestamp(index);
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.share),
                  tooltip: 'Bagikan',
                  onPressed: () => Share.shareXFiles([XFile(item.filePath)]),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            Flexible(
              child: InteractiveViewer(
                child: Image.file(File(item.filePath), fit: BoxFit.contain),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String formattedTime = DateFormat(
      'dd MMM yyyy, HH:mm:ss',
    ).format(_now.toLocal());
    final String gpsLabel = _currentPosition != null
        ? '${_currentPosition!.latitude.toStringAsFixed(6)}, ${_currentPosition!.longitude.toStringAsFixed(6)}'
        : (_isRefreshingLocation ? 'Mencari lokasi GPS...' : 'GPS tidak aktif');

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Image.asset('assets/images/ajl-warehouse.png'),
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'AJL Timestamp',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _showPermissionsDialog,
            tooltip: 'Izin Aplikasi',
            icon: Icon(
              _permissionStatus?.allGranted == true
                  ? Icons.verified_user
                  : Icons.admin_panel_settings_outlined,
            ),
          ),
          IconButton(
            onPressed: _isRefreshingLocation ? null : _initLocation,
            tooltip: 'Perbarui GPS',
            icon: _isRefreshingLocation
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.my_location),
          ),
        ],
      ),
      body: Stack(
        children: [
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Live Info Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0D47A1).withValues(alpha: 0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.access_time,
                            color: Colors.white70,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '$formattedTime WIB',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            _currentPosition != null
                                ? Icons.location_on
                                : Icons.location_searching,
                            color: _currentPosition != null
                                ? Colors.greenAccent
                                : Colors.amberAccent,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'GPS: $gpsLabel',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                if (_permissionStatus != null &&
                    !_permissionStatus!.allGranted) ...[
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: _showPermissionsDialog,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.amber.shade300),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.amber.shade900,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Beberapa izin (Kamera/GPS/Galeri/Notif) belum aktif. Ketuk untuk mengatur.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.amber.shade900,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 16),

                // Label Input
                TextField(
                  controller: _labelController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: 'Judul / Label Watermark',
                    hintText: 'Contoh: AJL - TIMESTAMP',
                    prefixIcon: const Icon(Icons.label_outline),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Action Buttons
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: _isProcessing
                            ? null
                            : () => _captureAndSave(ImageSource.camera),
                        icon: const Icon(Icons.camera_alt, size: 22),
                        label: const Text(
                          'Ambil Foto',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0D47A1),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isProcessing
                            ? null
                            : () => _captureAndSave(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text(
                          'Galeri',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0D47A1),
                          side: const BorderSide(color: Color(0xFF0D47A1)),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 8),
                Text(
                  'Setiap foto yang diambil otomatis diberi watermark waktu & GPS lalu langsung tersimpan ke Galeri (album AJL Timestamp).',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 24),

                // Recent Captured Photos
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Hasil Foto (${_capturedPhotos.length})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    if (_capturedPhotos.isNotEmpty)
                      TextButton(
                        onPressed: () => setState(() => _capturedPhotos.clear()),
                        child: const Text('Bersihkan Daftar'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),

                if (_capturedPhotos.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 40,
                      horizontal: 16,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.add_a_photo_outlined,
                          size: 48,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Belum ada foto diambil',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Tekan tombol "Ambil Foto" untuk memotret dengan timestamp otomatis.',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade500,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                else
                  ..._capturedPhotos.asMap().entries.map((entry) {
                    final int index = entry.key;
                    final WatermarkResult item = entry.value;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.grey.shade200),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _openPreview(item, index),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.file(
                                  File(item.filePath),
                                  width: 76,
                                  height: 76,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.label,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      item.timeText,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey.shade700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      item.gpsText,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.check_circle,
                                          size: 14,
                                          color: Colors.green.shade700,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Tersimpan di Galeri',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.green.shade700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(
                                      Icons.edit_calendar_outlined,
                                      color: Color(0xFF0D47A1),
                                    ),
                                    tooltip: 'Edit Waktu & Jam',
                                    onPressed: _isProcessing
                                        ? null
                                        : () => _editPhotoTimestamp(index),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.share_outlined),
                                    tooltip: 'Bagikan',
                                    onPressed: () => Share.shareXFiles([
                                      XFile(item.filePath),
                                    ]),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
          if (_isProcessing)
            Container(
              color: Colors.black.withValues(alpha: 0.45),
              child: const Center(
                child: Card(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 28, vertical: 22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 14),
                        Text(
                          'Memberi timestamp & menyimpan ke galeri...',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
