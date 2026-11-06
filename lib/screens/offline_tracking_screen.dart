import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../providers/sos_provider.dart';
import '../services/pdr_sensor_fusion_service.dart';

class Waypoint {
  final String id;
  final double latitude;
  final double longitude;
  final double altitude;
  final DateTime timestamp;
  final String name;

  Waypoint({
    required this.id,
    required this.latitude,
    required this.longitude,
    required this.altitude,
    required this.timestamp,
    required this.name,
  });
}

class OfflineTrackingScreen extends StatefulWidget {
  const OfflineTrackingScreen({super.key});

  @override
  State<OfflineTrackingScreen> createState() => _OfflineTrackingScreenState();
}

class _OfflineTrackingScreenState extends State<OfflineTrackingScreen> with SingleTickerProviderStateMixin {
  final List<Waypoint> _loggedWaypoints = [];
  late final MapController _mapController;
  late final AnimationController _pulseAnimationController;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _pulseAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    // Start hybrid tracking
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<PdrSensorFusionService>().startTracking();
      }
    });
  }

  @override
  void dispose() {
    _mapController.dispose();
    _pulseAnimationController.dispose();
    super.dispose();
  }

  void _logWaypoint(PdrSensorFusionService pdrService) {
    final count = _loggedWaypoints.length + 1;
    final wp = Waypoint(
      id: 'WP-${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}',
      latitude: pdrService.currentLat,
      longitude: pdrService.currentLng,
      altitude: pdrService.currentAlt,
      timestamp: DateTime.now(),
      name: 'WAYPOINT $count',
    );

    setState(() {
      _loggedWaypoints.insert(0, wp);
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF0F172A),
        content: Text(
          'LOGGED WAYPOINT: ${wp.name} (${wp.latitude.toStringAsFixed(4)}, ${wp.longitude.toStringAsFixed(4)})',
          style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Color(0xFF22D3EE)),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _clearWaypoints() {
    setState(() {
      _loggedWaypoints.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final sosProvider = context.watch<SosProvider>();
    final pdrService = context.watch<PdrSensorFusionService>();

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
            Icon(Icons.explore_outlined, color: Color(0xFF22D3EE), size: 18),
            SizedBox(width: 8),
            Text(
              'HYBRID TRACKER',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Dynamic State Header Indicator
            _buildTrackingHeader(pdrService),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    // Dynamic Telemetry HUD Panel
                    _buildTelemetryHud(pdrService),

                    const SizedBox(height: 16),

                    // Stride Calibration Panel
                    _buildCalibrationCard(pdrService),

                    const SizedBox(height: 16),

                    // Interactive OpenStreetMap Layer with Dark Matrix Filter
                    _buildTacticalMap(pdrService),

                    const SizedBox(height: 20),

                    // Breadcrumb logged points
                    _buildWaypointLogSection(),
                  ],
                ),
              ),
            ),

            // SOS Quick-Trigger Actions Panel
            _buildBottomSosPanel(sosProvider, pdrService),
          ],
        ),
      ),
    );
  }

  Widget _buildTrackingHeader(PdrSensorFusionService pdrService) {
    final isGpsActive = pdrService.currentState == TrackingState.gpsActive;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: const Color(0xFF0D0D0D),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              AnimatedBuilder(
                animation: _pulseAnimationController,
                builder: (context, child) {
                  return Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: isGpsActive
                          ? const Color(0xFF10B981)
                          : const Color(0xFFF59E0B).withValues(alpha: _pulseAnimationController.value),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: isGpsActive ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                          blurRadius: isGpsActive ? 2 : 6 * _pulseAnimationController.value,
                        )
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),
              Text(
                isGpsActive ? 'GPS ACTIVE (ACCURACY: ${pdrService.latestGpsAccuracy.toStringAsFixed(1)}m)' : 'DEAD RECKONING (PDR COMPASS MODE)',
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
            'STEPS: ${pdrService.stepsCount}',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              color: Color(0xFF22D3EE),
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTelemetryHud(PdrSensorFusionService pdrService) {
    final latStr = pdrService.currentLat.toStringAsFixed(6);
    final lngStr = pdrService.currentLng.toStringAsFixed(6);
    final altStr = '${pdrService.currentAlt.toStringAsFixed(1)}m';
    final strideStr = '${pdrService.strideLength.toStringAsFixed(2)}m';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF0F0F11),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'HYBRID NAVIGATION TELEMETRY HUD',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 9,
              fontWeight: FontWeight.bold,
              color: Color(0xFF94A3B8),
              letterSpacing: 1,
            ),
          ),
          const Divider(color: Color(0xFF1E293B), height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildHudColumn('LATITUDE (EST.)', latStr, const Color(0xFF22D3EE)),
              _buildHudColumn('LONGITUDE (EST.)', lngStr, const Color(0xFF22D3EE)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildHudColumn('ALTITUDE', altStr, Colors.white),
              _buildHudColumn('FUSION HEADING', '${pdrService.heading.toStringAsFixed(0)}°', Colors.white),
              _buildHudColumn('STRIDE STEP', strideStr, Colors.white),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCalibrationCard(PdrSensorFusionService pdrService) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0F0F11),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'PDR PROFILE & CALIBRATION',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF64748B),
                ),
              ),
              GestureDetector(
                onTap: () {
                  // Reset back to college center
                  pdrService.calibrateLocation(10.82804, 77.06054, 250.0);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      backgroundColor: Color(0xFF0F172A),
                      content: Text(
                        'CALIBRATED TO SRI ESHWAR BASE COORDS',
                        style: TextStyle(fontFamily: 'monospace', fontSize: 10, color: Color(0xFF34D399)),
                      ),
                    ),
                  );
                },
                child: const Text(
                  'RESET TO BASE',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9,
                    color: Color(0xFF34D399),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text(
                'HEIGHT: ',
                style: TextStyle(fontFamily: 'monospace', fontSize: 10, color: Colors.white),
              ),
              Expanded(
                child: Slider(
                  value: pdrService.userHeight,
                  min: 1.4,
                  max: 2.2,
                  divisions: 16,
                  activeColor: const Color(0xFF22D3EE),
                  inactiveColor: const Color(0xFF1E293B),
                  onChanged: (val) {
                    pdrService.userHeight = val;
                  },
                ),
              ),
              Text(
                '${pdrService.userHeight.toStringAsFixed(2)}m',
                style: const TextStyle(fontFamily: 'monospace', fontSize: 10, color: Colors.white),
              ),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildHudColumn(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 9,
            color: Color(0xFF64748B),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildTacticalMap(PdrSensorFusionService pdrService) {
    return Container(
      height: 320,
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF0F0F11),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1E293B)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: LatLng(pdrService.currentLat, pdrService.currentLng),
            initialZoom: 16.0,
            maxZoom: 18.0,
            minZoom: 3.0,
          ),
          children: [
            // OSM TileLayer with Dark Matrix invert filter
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.trailguide.sos',
              tileBuilder: (context, tileWidget, tile) {
                return ColorFiltered(
                  colorFilter: const ColorFilter.matrix([
                    -0.2126, -0.7152, -0.0722,  0, 255,
                    -0.2126, -0.7152, -0.0722,  0, 255,
                    -0.2126, -0.7152, -0.0722,  0, 255,
                     0,       0,       0,       1,   0,
                  ]),
                  child: tileWidget,
                );
              },
            ),

            // Polyline trace path linking logged waypoints
            PolylineLayer(
              polylines: [
                Polyline(
                  points: [
                    LatLng(pdrService.currentLat, pdrService.currentLng),
                    ..._loggedWaypoints.map((wp) => LatLng(wp.latitude, wp.longitude)),
                  ],
                  color: const Color(0xFF22D3EE),
                  strokeWidth: 3.0,
                  pattern: const StrokePattern.dotted(),
                ),
              ],
            ),

            // Pin Markers
            MarkerLayer(
              markers: [
                // Current position pulse dot
                Marker(
                  point: LatLng(pdrService.currentLat, pdrService.currentLng),
                  width: 32,
                  height: 32,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: const Color(0xFF22D3EE).withValues(alpha: 0.25),
                          shape: BoxShape.circle,
                        ),
                      ),
                      Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(
                          color: Color(0xFF22D3EE),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ),

                // Logged waypoints flags
                ..._loggedWaypoints.map(
                  (wp) => Marker(
                    point: LatLng(wp.latitude, wp.longitude),
                    width: 24,
                    height: 24,
                    child: const Icon(
                      Icons.location_pin,
                      color: Color(0xFFEF4444),
                      size: 20,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWaypointLogSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'OFFLINE WAYPOINT LOG',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Color(0xFF94A3B8),
              ),
            ),
            if (_loggedWaypoints.isNotEmpty)
              GestureDetector(
                onTap: _clearWaypoints,
                child: const Text(
                  'CLEAR ALL',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: Color(0xFFEF4444),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),

        if (_loggedWaypoints.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xFF0F0F11),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: const Center(
              child: Text(
                'No waypoints logged yet. Press Log Waypoint below.',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  color: Color(0xFF475569),
                ),
              ),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _loggedWaypoints.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final wp = _loggedWaypoints[index];
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F0F11),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF1E293B)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.location_pin, color: Color(0xFF22D3EE), size: 18),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                wp.name,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                wp.id,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 9,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'GPS: ${wp.latitude.toStringAsFixed(5)}, ${wp.longitude.toStringAsFixed(5)} | ALT: ${wp.altitude.toStringAsFixed(1)}m',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildBottomSosPanel(SosProvider provider, PdrSensorFusionService pdrService) {
    final isSosActive = provider.activeAlert != null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: Color(0xFF0A0A0A),
        border: Border(top: BorderSide(color: Color(0xFF1E293B))),
      ),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                onPressed: () => _logWaypoint(pdrService),
                icon: const Icon(Icons.add_location_alt_outlined, size: 16),
                label: const Text('LOG WAYPOINT'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F172A),
                  foregroundColor: const Color(0xFF22D3EE),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: const BorderSide(color: Color(0xFF22D3EE)),
                  ),
                  textStyle: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                onPressed: () {
                  if (isSosActive) {
                    provider.cancelEmergencySos();
                  } else {
                    provider.dispatchEmergencySos();
                  }
                },
                icon: Icon(
                  isSosActive ? Icons.cancel : Icons.warning_amber_rounded,
                  size: 16,
                ),
                label: Text(isSosActive ? 'CANCEL SOS' : 'DISPATCH SOS'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isSosActive ? const Color(0xFF7F1D1D) : const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  textStyle: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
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
