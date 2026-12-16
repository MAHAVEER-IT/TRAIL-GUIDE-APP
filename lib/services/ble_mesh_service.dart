import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_ble_peripheral/flutter_ble_peripheral.dart';
import 'package:uuid/uuid.dart';
import '../models/emergency_alert_model.dart';
import 'database_service.dart';

/// Store-carry-forward BLE transport. Advertising is a discovery/control
/// channel: compact frames rotate so one alert cannot starve relays or ACKs.
class BleMeshService {
  static const int manufacturerId = 0xFFFF;
  static const Duration _slot = Duration(seconds: 3);
  static const int _maxHops = 8;

  static String? _deviceId;
  static StreamSubscription<List<ScanResult>>? _scanSubscription;
  static Timer? _rotationTimer;
  static bool _isScanning = false;
  static bool _isAdvertising = false;
  static final FlutterBlePeripheral _blePeripheral = FlutterBlePeripheral();
  static final Map<String, Uint8List> _frames = {};
  static final Set<int> _acknowledged = {};
  static int _nextFrame = 0;
  static void Function(String sosId, String receiverId)? _onAcknowledged;

  static String get deviceId =>
      _deviceId ??= 'DEV-${const Uuid().v4().substring(0, 8).toUpperCase()}';
  static bool get isScanning => _isScanning;
  static bool get isAdvertising => _isAdvertising;

  /// Permissions only grant access; Android still requires a user-mediated
  /// adapter enable request. This waits for the resulting ON state.
  static Future<bool> ensureBluetoothEnabled() async {
    if (!await FlutterBluePlus.isSupported) return false;
    if (await FlutterBluePlus.adapterState.first == BluetoothAdapterState.on)
      return true;
    try {
      await FlutterBluePlus.turnOn(timeout: 20);
      return await FlutterBluePlus.adapterState.first ==
          BluetoothAdapterState.on;
    } catch (_) {
      return false;
    }
  }

  static Future<void> startMeshScanner({
    required Function(EmergencyAlertModel alert, String message)
    onAlertReceived,
    void Function(String sosId, String receiverId)? onAcknowledged,
  }) async {
    _onAcknowledged = onAcknowledged;
    if (_isScanning || !await ensureBluetoothEnabled()) return;
    try {
      _scanSubscription = FlutterBluePlus.scanResults.listen((results) async {
        for (final result in results) {
          final raw = result.advertisementData.manufacturerData[manufacturerId];
          if (raw == null) continue;
          final frame = Uint8List.fromList(raw);
          final ackId = EmergencyAlertModel.acknowledgedMessageId(frame);
          if (ackId != null) {
            if (_acknowledged.add(ackId)) {
              final localSosId = _frames.keys
                  .where((key) => key.startsWith('sos:'))
                  .map((key) => key.substring(4))
                  .firstWhere(
                    (id) => EmergencyAlertModel.messageIdFor(id) == ackId,
                    orElse: () =>
                        'SOS-${ackId.toRadixString(16).padLeft(8, '0').toUpperCase()}',
                  );
              _onAcknowledged?.call(
                localSosId,
                result.device.remoteId.toString(),
              );
            }
            continue;
          }
          final alert = EmergencyAlertModel.fromBleFrame(frame);
          if (alert == null || alert.hopCount >= _maxHops) continue;
          final isNew = await DatabaseService.saveAlert(alert);
          if (!isNew) continue;
          onAlertReceived(
            alert,
            'MESH RECEIVED: ${alert.sosId}; sending receipt ACK and queuing relay (hop ${alert.hopCount + 1}).',
          );
          await _enqueueAck(alert.sosId);
          await _enqueueRelay(
            alert.copyWith(
              relayDeviceId: deviceId,
              hopCount: alert.hopCount + 1,
            ),
          );
        }
      });
      await FlutterBluePlus.startScan(
        continuousUpdates: true,
        androidUsesFineLocation: false,
      );
      _isScanning = true;
    } catch (e) {
      _isScanning = false;
      if (kDebugMode) debugPrint('BLE SCAN ERROR: $e');
    }
  }

  static Future<bool> broadcastSosAlert(EmergencyAlertModel alert) async {
    if (!await ensureBluetoothEnabled()) return false;
    _frames['sos:${alert.sosId}'] = alert.toBleFrame();
    _startRotation();
    await _advertiseNext();
    return _isAdvertising;
  }

  static Future<void> _enqueueRelay(EmergencyAlertModel alert) async {
    _frames.putIfAbsent('relay:${alert.sosId}', alert.toBleFrame);
    _startRotation();
    await _advertiseNext();
  }

  static Future<void> _enqueueAck(String sosId) async {
    _frames['ack:$sosId'] = EmergencyAlertModel.acknowledgementFrame(
      sosId,
      deviceId,
    );
    _startRotation();
    await _advertiseNext();
  }

  static void _startRotation() {
    _rotationTimer ??= Timer.periodic(_slot, (_) => _advertiseNext());
  }

  static Future<void> _advertiseNext() async {
    if (_frames.isEmpty || !await ensureBluetoothEnabled()) return;
    final entries = _frames.entries.toList(growable: false);
    final frame = entries[_nextFrame++ % entries.length].value;
    try {
      // A 128-bit UUID would make a 22-byte frame exceed the 31-byte legacy
      // advertisement budget, so the manufacturer frame is the entire packet.
      await _blePeripheral.stop();
      await _blePeripheral.start(
        advertiseData: AdvertiseData(
          manufacturerId: manufacturerId,
          manufacturerData: frame,
        ),
      );
      _isAdvertising = await _blePeripheral.isAdvertising;
    } catch (e) {
      _isAdvertising = false;
      if (kDebugMode) debugPrint('BLE ADVERTISE ERROR: $e');
    }
  }

  static Future<void> stopScanner() async {
    _isScanning = false;
    await _scanSubscription?.cancel();
    _scanSubscription = null;
    await FlutterBluePlus.stopScan();
  }

  static Future<void> stopAdvertising() async {
    _rotationTimer?.cancel();
    _rotationTimer = null;
    _frames.removeWhere((key, _) => key.startsWith('sos:'));
    try {
      if (_frames.isEmpty) await _blePeripheral.stop();
      _isAdvertising = _frames.isNotEmpty && await _blePeripheral.isAdvertising;
    } catch (_) {
      _isAdvertising = false;
    }
  }
}
