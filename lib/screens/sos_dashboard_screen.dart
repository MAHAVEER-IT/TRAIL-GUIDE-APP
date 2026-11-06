import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sos_provider.dart';
import '../models/emergency_alert_model.dart';
import 'offline_tracking_screen.dart';

class SosDashboardScreen extends StatefulWidget {
  const SosDashboardScreen({super.key});

  @override
  State<SosDashboardScreen> createState() => _SosDashboardScreenState();
}

class _SosDashboardScreenState extends State<SosDashboardScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  double _holdProgress = 0.0;
  bool _isHolding = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<SosProvider>().initServices();
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _onSosHoldProgress(double delta) {
    setState(() {
      _holdProgress = (_holdProgress + delta).clamp(0.0, 1.0);
    });

    if (_holdProgress >= 1.0 && !_isHolding) {
      _isHolding = true;
      context.read<SosProvider>().dispatchEmergencySos();
    }
  }

  void _resetHoldProgress() {
    setState(() {
      _holdProgress = 0.0;
      _isHolding = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final sosProvider = context.watch<SosProvider>();
    final isSosActive = sosProvider.activeAlert != null;

    return Scaffold(
      backgroundColor: const Color(0xFF050505),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0A0A),
        elevation: 0,
        title: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: Color(0xFF34D399),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'TRAILGUIDE',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 14,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
                color: Colors.white,
              ),
            ),
            const Text(
              ' • BLE MESH SOS',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                letterSpacing: 1.5,
                color: Color(0xFF34D399),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.explore_outlined, color: Color(0xFF22D3EE), size: 20),
            tooltip: 'Offline Tracker',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const OfflineTrackingScreen()),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildStatusBar(sosProvider),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _buildSosButton(context, sosProvider, isSosActive),
                    if (isSosActive) ...[
                      const SizedBox(height: 24),
                      _buildActiveAlertCard(sosProvider.activeAlert!),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBar(SosProvider provider) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: const Color(0xFF0D0D0D),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(Icons.router, color: Color(0xFF9CA3AF), size: 14),
              const SizedBox(width: 6),
              Text(
                'NODE: ${provider.deviceId}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  color: Color(0xFF9CA3AF),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF065F46).withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFF34D399).withValues(alpha: 0.3)),
                ),
                child: Text(
                  'UNSYNCED: ${provider.unsyncedCount}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9,
                    color: Color(0xFF34D399),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'SYNCED: ${provider.syncedCount}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSosButton(BuildContext context, SosProvider provider, bool isSosActive) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF0F0F11),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isSosActive ? const Color(0xFFEF4444) : const Color(0xFF1F2937),
        ),
        boxShadow: [
          BoxShadow(
            color: isSosActive
                ? const Color(0xFFEF4444).withValues(alpha: 0.2)
                : Colors.black.withValues(alpha: 0.5),
            blurRadius: 20,
            spreadRadius: 2,
          )
        ],
      ),
      child: Column(
        children: [
          Text(
            isSosActive ? 'EMERGENCY BEACON ACTIVE' : 'HOLD 3 SECONDS FOR EMERGENCY SOS',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              letterSpacing: 1.5,
              fontWeight: FontWeight.bold,
              color: isSosActive ? const Color(0xFFEF4444) : const Color(0xFF9CA3AF),
            ),
          ),
          const SizedBox(height: 20),

          GestureDetector(
            onLongPressStart: (_) {
              if (isSosActive) return;
              _resetHoldProgress();
              Future.doWhile(() async {
                await Future.delayed(const Duration(milliseconds: 50));
                if (_holdProgress < 1.0 && !_isHolding) {
                  _onSosHoldProgress(0.035);
                  return true;
                }
                return false;
              });
            },
            onLongPressEnd: (_) {
              if (!isSosActive) _resetHoldProgress();
            },
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 150,
                  height: 150,
                  child: CircularProgressIndicator(
                    value: isSosActive ? 1.0 : _holdProgress,
                    strokeWidth: 6,
                    backgroundColor: const Color(0xFF1F2937),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isSosActive ? const Color(0xFFEF4444) : const Color(0xFF34D399),
                    ),
                  ),
                ),
                Container(
                  width: 125,
                  height: 125,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: isSosActive
                          ? [const Color(0xFFDC2626), const Color(0xFF991B1B)]
                          : [const Color(0xFF111827), const Color(0xFF030712)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    border: Border.all(
                      color: isSosActive
                          ? const Color(0xFFFCA5A5)
                          : const Color(0xFF374151),
                      width: 2,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isSosActive ? Icons.warning_amber_rounded : Icons.sos_rounded,
                        size: 42,
                        color: isSosActive ? Colors.white : const Color(0xFFEF4444),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isSosActive ? 'BROADCASTING' : 'PRESS & HOLD',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: isSosActive ? Colors.white : const Color(0xFFD1D5DB),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          if (isSosActive)
            ElevatedButton.icon(
              onPressed: () => provider.cancelEmergencySos(),
              icon: const Icon(Icons.cancel, size: 16),
              label: const Text('DEACTIVATE DISTRESS BEACON'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1F2937),
                foregroundColor: const Color(0xFFF87171),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                textStyle: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActiveAlertCard(EmergencyAlertModel alert) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF7F1D1D).withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'ID: ${alert.sosId}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFFCA5A5),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFDC2626),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'BLE ADVERTISING ACTIVE',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 8,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'GPS: ${alert.latitude.toStringAsFixed(5)}, ${alert.longitude.toStringAsFixed(5)} | ALT: ${alert.altitude?.toStringAsFixed(1)}m',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              color: Color(0xFFE5E7EB),
            ),
          ),
        ],
      ),
    );
  }
}
