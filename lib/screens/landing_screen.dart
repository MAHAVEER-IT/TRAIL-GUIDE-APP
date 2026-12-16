import 'package:flutter/material.dart';
import '../services/database_service.dart';
import '../ui/trail_ui.dart';
import 'offline_map_view_screen.dart';
import 'qr_scanner_screen.dart';
import 'sos_dashboard_screen.dart';

class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key});
  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  List<String> _cachedMapKeys = [];

  @override
  void initState() {
    super.initState();
    _loadCachedMaps();
  }

  void _loadCachedMaps() {
    if (mounted)
      setState(() => _cachedMapKeys = DatabaseService.getAllMapKeys());
  }

  String _name(String key) {
    if (key == 'sec_campus_v1' || key == 'sec-campus')
      return 'Sri Eshwar campus';
    if (key == 'sumatra-jungle' || key == 'sumatra_jungle_v1')
      return 'Sumatra jungle';
    return key.replaceAll('_', ' ').replaceAll('-', ' ');
  }

  Future<void> _delete(String key) async {
    await DatabaseService.deleteMap(key);
    _loadCachedMaps();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 32),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                _header(),
                const SizedBox(height: 30),
                _primaryAction(),
                const SizedBox(height: 12),
                _sosAction(),
                const SizedBox(height: 30),
                const TrailSectionLabel(
                  'Your offline maps',
                  icon: Icons.layers_outlined,
                ),
                const SizedBox(height: 12),
                _maps(),
              ]),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _header() => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Icon(Icons.terrain_rounded, color: TrailColors.lime, size: 28),
          SizedBox(width: 10),
          Text(
            'TRAILGUIDE',
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w900,
              letterSpacing: 2.2,
              color: TrailColors.mist,
            ),
          ),
        ],
      ),
      SizedBox(height: 9),
      Text(
        'Your offline trail kit. Maps, position, and SOS work without a signal.',
        style: TextStyle(fontSize: 14, height: 1.45, color: Color(0xFFB7C5BA)),
      ),
    ],
  );

  Widget _primaryAction() => TrailTapPanel(
    color: TrailColors.lime,
    borderColor: TrailColors.lime,
    onTap: () async {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const QRMapScannerScreen()));
      _loadCachedMaps();
    },
    child: const Padding(
      padding: EdgeInsets.all(20),
      child: Row(
        children: [
          Icon(Icons.qr_code_scanner_rounded, size: 32, color: TrailColors.ink),
          SizedBox(width: 17),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ADD A MAP',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                    color: TrailColors.ink,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Scan a trail QR code to save it for offline use.',
                  style: TextStyle(fontSize: 12, color: TrailColors.ink),
                ),
              ],
            ),
          ),
          Icon(Icons.arrow_forward_rounded, color: TrailColors.ink),
        ],
      ),
    ),
  );

  Widget _sosAction() => TrailTapPanel(
    borderColor: const Color(0xFF815147),
    color: const Color(0xFF2B211D),
    onTap: () => Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const SosDashboardScreen())),
    child: const Padding(
      padding: EdgeInsets.all(18),
      child: Row(
        children: [
          Icon(Icons.sos_rounded, color: TrailColors.danger, size: 29),
          SizedBox(width: 17),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'EMERGENCY SOS',
                  style: TextStyle(
                    color: TrailColors.mist,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Send a relay beacon to nearby phones.',
                  style: TextStyle(color: Color(0xFFCDBAB3), fontSize: 12),
                ),
              ],
            ),
          ),
          Icon(Icons.arrow_forward_rounded, color: TrailColors.danger),
        ],
      ),
    ),
  );

  Widget _maps() {
    if (_cachedMapKeys.isEmpty) {
      return const TrailPanel(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 26),
          child: Column(
            children: [
              Icon(Icons.map_outlined, size: 35, color: TrailColors.moss),
              SizedBox(height: 10),
              Text(
                'No offline maps yet',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: TrailColors.mist,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Use “Add a map” before you head out.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFFB7C5BA), fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      children: _cachedMapKeys
          .map(
            (key) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TrailPanel(
                padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
                child: Row(
                  children: [
                    const Icon(Icons.map_outlined, color: TrailColors.lime),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _name(key),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: TrailColors.mist,
                            ),
                          ),
                          const SizedBox(height: 3),
                          const Text(
                            'Saved for offline use',
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFFB7C5BA),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => _delete(key),
                      icon: const Icon(
                        Icons.delete_outline,
                        color: Color(0xFFE3A49A),
                      ),
                      tooltip: 'Remove map',
                    ),
                    IconButton(
                      onPressed: () {
                        final map = DatabaseService.getMap(key);
                        if (map != null)
                          Navigator.of(context)
                              .push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      OfflineMapViewScreen(mapDataJson: map),
                                ),
                              )
                              .then((_) => _loadCachedMaps());
                      },
                      icon: const Icon(
                        Icons.arrow_forward_rounded,
                        color: TrailColors.lime,
                      ),
                      tooltip: 'Open map',
                    ),
                  ],
                ),
              ),
            ),
          )
          .toList(),
    );
  }
}
