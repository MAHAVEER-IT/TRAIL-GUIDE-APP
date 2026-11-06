import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:mobile_scanner/mobile_scanner.dart';
import '../services/database_service.dart';
import 'offline_map_view_screen.dart';

class QRMapScannerScreen extends StatefulWidget {
  const QRMapScannerScreen({super.key});

  @override
  State<QRMapScannerScreen> createState() => _QRMapScannerScreenState();
}

class _QRMapScannerScreenState extends State<QRMapScannerScreen> {
  bool _isDownloading = false;
  bool _hasProcessed = false;
  String _statusMessage = "Point camera at any Sector Blueprint QR Code";
  MobileScannerController? _scannerController;

  @override
  void initState() {
    super.initState();
    _scannerController = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
      returnImage: false,
    );
  }

  @override
  void dispose() {
    _scannerController?.dispose();
    super.dispose();
  }

  Future<void> _processMapPayload(String mapId, String? jsonUrl) async {
    if (!mounted) return;

    setState(() {
      _isDownloading = true;
      _statusMessage = "Checking local offline cache for $mapId...";
    });

    // 1. Check if the map is ALREADY stored locally in offline database
    if (DatabaseService.hasMap(mapId)) {
      final localData = DatabaseService.getMap(mapId);
      if (localData != null && localData.trim().isNotEmpty) {
        await _scannerController?.stop();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFF047857),
              content: Text(
                'LOADED FROM OFFLINE CACHE: $mapId',
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Colors.white),
              ),
            ),
          );

          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => OfflineMapViewScreen(mapDataJson: localData),
            ),
          );
        }
        return;
      }
    }

    // 2. If not stored locally, attempt network download or fallback
    String? mapJsonContent;

    if (jsonUrl != null && jsonUrl.isNotEmpty) {
      setState(() {
        _statusMessage = "Downloading vector topology package ($mapId)...";
      });

      try {
        final response = await http
            .get(Uri.parse(jsonUrl))
            .timeout(const Duration(seconds: 8));

        if (response.statusCode == 200 && response.body.trim().isNotEmpty) {
          mapJsonContent = response.body;
        }
      } catch (e) {
        debugPrint("Network download failed for $jsonUrl: $e");
      }
    }

    // 3. If download failed or returned 404, check bundled offline assets fallback
    if (mapJsonContent == null) {
      setState(() {
        _statusMessage = "Loading bundled sector topology...";
      });

      String? assetPath;
      if (mapId == 'sec_campus_v1' || mapId == 'sec-campus' || mapId == 'sri-eswar-college') {
        assetPath = 'assets/data/sec-campus.geojson';
      } else if (mapId == 'sumatra-jungle' || mapId == 'sumatra_jungle_v1') {
        assetPath = 'assets/data/sumatra-jungle.geojson';
      }

      if (assetPath != null) {
        try {
          mapJsonContent = await rootBundle.loadString(assetPath);
        } catch (e) {
          debugPrint("Failed to load asset fallback $assetPath: $e");
        }
      }
    }

    // 4. Save to local Hive database if content is available
    if (mapJsonContent != null && mapJsonContent.trim().isNotEmpty) {
      await DatabaseService.saveMap(mapId, mapJsonContent);
      await _scannerController?.stop();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF0D9488),
            content: Text(
              'SAVED TO LOCAL STORAGE: $mapId',
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Colors.white),
            ),
          ),
        );

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => OfflineMapViewScreen(mapDataJson: mapJsonContent!),
          ),
        );
      }
    } else {
      // 5. If everything failed, inform user and allow rescanning
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF7F1D1D),
            content: Text(
              'Failed to retrieve map topology for $mapId. Please verify network or sector package.',
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Colors.white),
            ),
          ),
        );

        setState(() {
          _isDownloading = false;
          _hasProcessed = false;
          _statusMessage = "Point camera at any Sector Blueprint QR Code";
        });

        try {
          await _scannerController?.start();
        } catch (_) {}
      }
    }
  }

  void _handleBarcodeDetection(BarcodeCapture capture) {
    if (_hasProcessed || _isDownloading) return;

    for (final barcode in capture.barcodes) {
      final String? rawValue = barcode.rawValue;
      if (rawValue == null || rawValue.isEmpty) continue;

      if (rawValue.startsWith("trailguide://map/download")) {
        try {
          final Uri uri = Uri.parse(rawValue);
          final String? mapId = uri.queryParameters['id'];
          final String? downloadUrl = uri.queryParameters['url'];

          if (mapId != null && mapId.isNotEmpty) {
            _hasProcessed = true;
            _downloadAndStoreVectorMap(mapId, downloadUrl);
            break;
          }
        } catch (e) {
          debugPrint("Error parsing QR URL: $e");
        }
      } else if (rawValue.startsWith("http://") || rawValue.startsWith("https://")) {
        // Direct geojson URL
        if (rawValue.endsWith(".geojson") || rawValue.contains("geojson")) {
          final segments = Uri.parse(rawValue).pathSegments;
          final fileName = segments.isNotEmpty ? segments.last.replaceAll('.geojson', '') : 'custom_sector';
          _hasProcessed = true;
          _downloadAndStoreVectorMap(fileName, rawValue);
          break;
        }
      } else if (rawValue.trim().startsWith("{") && rawValue.contains('"features"')) {
        // Direct GeoJSON inline payload
        try {
          final decoded = json.decode(rawValue);
          final name = decoded['name'] ?? 'custom_sector_${DateTime.now().millisecondsSinceEpoch}';
          _hasProcessed = true;
          _saveInlineGeoJson(name.toString(), rawValue);
          break;
        } catch (_) {}
      }
    }
  }

  Future<void> _saveInlineGeoJson(String mapId, String jsonContent) async {
    setState(() => _isDownloading = true);
    await DatabaseService.saveMap(mapId, jsonContent);
    await _scannerController?.stop();

    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => OfflineMapViewScreen(mapDataJson: jsonContent),
        ),
      );
    }
  }

  void _downloadAndStoreVectorMap(String mapId, String? jsonUrl) {
    _processMapPayload(mapId, jsonUrl);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF050505),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0A0A),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Row(
          children: [
            Icon(Icons.qr_code_scanner, color: Color(0xFF34D399), size: 18),
            SizedBox(width: 8),
            Text(
              'SCAN OFFLINE MAP QR',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
      body: _isDownloading
          ? Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const CircularProgressIndicator(color: Color(0xFF34D399)),
                    const SizedBox(height: 24),
                    Text(
                      _statusMessage,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Color(0xFF94A3B8)),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          : Stack(
              children: [
                MobileScanner(
                  controller: _scannerController,
                  errorBuilder: (context, error) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.videocam_off_outlined, color: Color(0xFFF87171), size: 48),
                            const SizedBox(height: 12),
                            Text(
                              'Camera Preview Unavailable: ${error.errorCode.name}',
                              style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Colors.white70),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: () async {
                                try {
                                  await _scannerController?.start();
                                  if (mounted) setState(() {});
                                } catch (_) {}
                              },
                              icon: const Icon(Icons.refresh, size: 16),
                              label: const Text('RELOAD CAMERA', style: TextStyle(fontFamily: 'monospace', fontSize: 11)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF059669),
                                foregroundColor: Colors.white,
                              ),
                            )
                          ],
                        ),
                      ),
                    );
                  },
                  onDetect: _handleBarcodeDetection,
                ),
                // Overlay scanner HUD guide border
                Align(
                  alignment: Alignment.center,
                  child: Container(
                    width: 250,
                    height: 250,
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFF34D399).withValues(alpha: 0.8), width: 2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    color: Colors.black.withValues(alpha: 0.75),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _statusMessage,
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 10, color: Color(0xFF34D399)),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          "Align camera with Sri Eshwar or Sumatra Forest blueprint QR code on the Explore web portal.",
                          style: TextStyle(fontFamily: 'monospace', fontSize: 8, color: Color(0xFF94A3B8)),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              ],
            ),
    );
  }
}
