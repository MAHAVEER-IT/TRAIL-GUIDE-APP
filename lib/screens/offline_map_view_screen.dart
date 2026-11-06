import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../services/pdr_sensor_fusion_service.dart';
import '../providers/sos_provider.dart';

class OfflineMapViewScreen extends StatefulWidget {
  final String mapDataJson;

  const OfflineMapViewScreen({super.key, required this.mapDataJson});

  @override
  State<OfflineMapViewScreen> createState() => _OfflineMapViewScreenState();
}

class _OfflineMapViewScreenState extends State<OfflineMapViewScreen> with SingleTickerProviderStateMixin {
  List<Marker> _markers = [];
  List<Polyline> _polylines = [];
  late final MapController _mapController;
  late final AnimationController _pulseAnimationController;
  
  String _sectorName = 'OFFLINE TACTICAL MAP';
  LatLng _sectorCenter = const LatLng(10.828040262684885, 77.06054236845684);

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _pulseAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    
    _parseGeoJsonAndBuildFeatures();

    // Start hybrid tracking and center map on sector
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<PdrSensorFusionService>().startTracking();
        _mapController.move(_sectorCenter, 17.0);
      }
    });
  }

  @override
  void dispose() {
    _mapController.dispose();
    _pulseAnimationController.dispose();
    super.dispose();
  }

  void _parseGeoJsonAndBuildFeatures() {
    try {
      final Map<String, dynamic> data = json.decode(widget.mapDataJson);
      final List<dynamic> features = data['features'] ?? [];

      final List<Marker> loadedMarkers = [];
      final List<Polyline> loadedPolylines = [];

      for (var feature in features) {
        final geometry = feature['geometry'] as Map<String, dynamic>?;
        final properties = feature['properties'] as Map<String, dynamic>?;
        if (geometry == null || properties == null) continue;

        final type = geometry['type'];
        final String name = properties['name'] ?? 'Unnamed Landmark';

        if (type == 'Point') {
          final List<dynamic> coords = geometry['coordinates'];
          final double lng = (coords[0] as num).toDouble();
          final double lat = (coords[1] as num).toDouble();

          loadedMarkers.add(
            Marker(
              point: LatLng(lat, lng),
              width: 90.0,
              height: 70.0,
              child: GestureDetector(
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: const Color(0xFF0F172A),
                      content: Text(
                        '$name [Category: ${properties['category'] ?? 'General'}]',
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Color(0xFF34D399)),
                      ),
                    ),
                  );
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.location_on, color: Color(0xFF34D399), size: 26),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.8),
                        border: Border.all(color: const Color(0xFF34D399).withValues(alpha: 0.3)),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        name,
                        style: const TextStyle(color: Colors.white, fontSize: 8, fontFamily: 'monospace'),
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    )
                  ],
                ),
              ),
            ),
          );
        } else if (type == 'LineString') {
          final List<dynamic> coordsList = geometry['coordinates'];
          final List<LatLng> points = coordsList.map((c) {
            final double lng = (c[0] as num).toDouble();
            final double lat = (c[1] as num).toDouble();
            return LatLng(lat, lng);
          }).toList();

          loadedPolylines.add(
            Polyline(
              points: points,
              color: const Color(0xFF34D399),
              strokeWidth: 3.0,
              pattern: StrokePattern.dashed(segments: const [12.0, 6.0]),
            ),
          );
        }
      }

      String name = _sectorName;
      if (data['name'] != null) {
        name = data['name'].toString().replaceAll('_', ' ').toUpperCase();
      }

      LatLng center = _sectorCenter;
      if (loadedMarkers.isNotEmpty) {
        center = loadedMarkers.first.point;
      } else if (loadedPolylines.isNotEmpty && loadedPolylines.first.points.isNotEmpty) {
        center = loadedPolylines.first.points.first;
      }

      setState(() {
        _markers = loadedMarkers;
        _polylines = loadedPolylines;
        _sectorName = name;
        _sectorCenter = center;
      });
    } catch (e) {
      debugPrint('GeoJSON Parse Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pdrService = context.watch<PdrSensorFusionService>();
    final sosProvider = context.watch<SosProvider>();
    final isGpsActive = pdrService.currentState == TrackingState.gpsActive;

    // Create custom pulsing marker at user's current estimated location
    final hikerMarker = Marker(
      point: LatLng(pdrService.currentLat, pdrService.currentLng),
      width: 32,
      height: 32,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _pulseAnimationController,
            builder: (context, child) {
              return Container(
                width: 24 * _pulseAnimationController.value,
                height: 24 * _pulseAnimationController.value,
                decoration: BoxDecoration(
                  color: const Color(0xFF22D3EE).withValues(alpha: 0.3 * (1.0 - _pulseAnimationController.value)),
                  shape: BoxShape.circle,
                ),
              );
            },
          ),
          Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(
              color: Color(0xFF22D3EE),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0xFF22D3EE),
                  blurRadius: 4,
                )
              ],
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: const Color(0xFF050505),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0A0A),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          children: [
            const Icon(Icons.map_outlined, color: Color(0xFF34D399), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _sectorName,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                  color: Colors.white,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      body: Stack(
        children: [
          // Flutter Map View
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: LatLng(pdrService.currentLat, pdrService.currentLng),
              initialZoom: 17.5,
              maxZoom: 19.0,
              minZoom: 15.0,
            ),
            children: [
              // OSM base tile layer with dark cockpit matrix filter
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.trailguide.sos',
                tileBuilder: (context, tileWidget, tile) {
                  return ColorFiltered(
                    colorFilter: const ColorFilter.matrix([
                      -0.2126, -0.7152, -0.0722,  0, 255, // Invert Red
                      -0.2126, -0.7152, -0.0722,  0, 255, // Invert Green
                      -0.2126, -0.7152, -0.0722,  0, 255, // Invert Blue
                       0,       0,       0,       1,   0, // Alpha
                    ]),
                    child: tileWidget,
                  );
                },
              ),
              
              // Draw trails/paths
              PolylineLayer(polylines: _polylines),

              // Draw landmarks + live hiker marker
              MarkerLayer(markers: [..._markers, hikerMarker]),
            ],
          ),

          // Floating Top Status Header Card
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xEC0A0A0A),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF1E293B)),
                boxShadow: const [
                  BoxShadow(color: Colors.black54, blurRadius: 10, offset: Offset(0, 4))
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: isGpsActive ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isGpsActive ? 'GPS ACTIVE' : 'DEAD RECKONING PDR',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: isGpsActive ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'STEPS: ${pdrService.stepsCount} | H: ${pdrService.heading.toStringAsFixed(0)}°',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Floating Action Buttons on Bottom Right (Center Map)
          Positioned(
            bottom: 24,
            right: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton.small(
                  heroTag: 'center_hiker_fab',
                  onPressed: () {
                    _mapController.move(
                      LatLng(pdrService.currentLat, pdrService.currentLng),
                      17.5,
                    );
                  },
                  backgroundColor: const Color(0xFF0F0F11),
                  foregroundColor: const Color(0xFF22D3EE),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: const BorderSide(color: Color(0xFF22D3EE), width: 1),
                  ),
                  child: const Icon(Icons.my_location, size: 16),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'recenter_campus_fab',
                  onPressed: () {
                    _mapController.move(_sectorCenter, 17.0);
                  },
                  backgroundColor: const Color(0xFF0F0F11),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: const BorderSide(color: Color(0xFF1E293B), width: 1),
                  ),
                  child: const Icon(Icons.center_focus_strong, size: 16),
                ),
              ],
            ),
          ),

          // Floating Round Red SOS Button on Bottom Left
          Positioned(
            bottom: 24,
            left: 16,
            child: FloatingActionButton(
              heroTag: 'map_sos_fab',
              onPressed: () {
                if (sosProvider.activeAlert != null) {
                  sosProvider.cancelEmergencySos();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      backgroundColor: Color(0xFF7F1D1D),
                      content: Text(
                        'SOS BROADCAST CANCELLED',
                        style: TextStyle(fontFamily: 'monospace', fontSize: 10, color: Colors.white),
                      ),
                    ),
                  );
                } else {
                  sosProvider.dispatchEmergencySos();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      backgroundColor: Color(0xFF10B981),
                      content: Text(
                        'SOS BROADCAST BEACON DISPATCHED',
                        style: TextStyle(fontFamily: 'monospace', fontSize: 10, color: Colors.white),
                      ),
                    ),
                  );
                }
              },
              backgroundColor: sosProvider.activeAlert != null ? const Color(0xFF7F1D1D) : const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: const CircleBorder(
                side: BorderSide(color: Colors.white30, width: 1.5),
              ),
              elevation: 8,
              child: const Text(
                'SOS',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
