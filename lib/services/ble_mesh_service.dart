import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_ble_peripheral/flutter_ble_peripheral.dart';
import 'package:uuid/uuid.dart';
import '../models/emergency_alert_model.dart';
import 'database_service.dart';

class BleMeshService {
  static const String customServiceUuid = "0000feaa-0000-1000-8000-00805f9b34fb";
  static const int manufacturerId = 0xFFFF; // Custom Mesh Manufacturer ID identifier

  static String? _deviceId;
  static StreamSubscription<List<ScanResult>>? _scanSubscription;
  static bool _isScanning = false;
  static bool _isAdvertising = false;
  static final FlutterBlePeripheral _blePeripheral = FlutterBlePeripheral();

  /// Get or generate unique local device identifier
  static String get deviceId {
    _deviceId ??= 'DEV-${const Uuid().v4().substring(0, 8).toUpperCase()}';
    return _deviceId!;
  }

  static bool get isScanning => _isScanning;
  static bool get isAdvertising => _isAdvertising;

  /// Start background continuous scan for nearby BLE distress packets
  static Future<void> startMeshScanner({
    required Function(EmergencyAlertModel alert, String message) onAlertReceived,
  }) async {
    if (_isScanning) return;

    // Check Bluetooth availability
    if (await FlutterBluePlus.isSupported == false) {
      return;
    }

    _isScanning = true;

    try {
      // Listen to scan results
      _scanSubscription = FlutterBluePlus.scanResults.listen((results) async {
        for (ScanResult r in results) {
          final manufacturerData = r.advertisementData.manufacturerData;
          if (manufacturerData.containsKey(manufacturerId)) {
            final rawBytes = manufacturerData[manufacturerId]!;
            final payloadStr = utf8.decode(rawBytes);

            final alert = EmergencyAlertModel.fromBlePayloadString(payloadStr, deviceId);
            if (alert != null) {
              // Deduplicate and process alert in Hive DB
              final isNew = await DatabaseService.saveAlert(alert);
              if (isNew) {
                onAlertReceived(
                  alert,
                  'MESH RELAY: Received new SOS packet (${alert.sosId}) | Hop Count: ${alert.hopCount}',
                );

                // Re-broadcast (Relay mode): Increment hop count and advertise
                final relayedAlert = alert.copyWith(
                  relayDeviceId: deviceId,
                  hopCount: alert.hopCount + 1,
                );
                await broadcastSosAlert(relayedAlert);
              }
            }
          }
        }
      });

      await FlutterBluePlus.startScan(
        continuousUpdates: true,
        androidUsesFineLocation: true,
      );
    } catch (e) {
      _isScanning = false;
    }
  }

  /// Broadcast/Advertise an Emergency SOS alert packet over BLE using hardware peripheral modes
  static Future<void> broadcastSosAlert(EmergencyAlertModel alert) async {
    _isAdvertising = true;
    final payloadString = alert.toBlePayloadString();
    final List<int> payloadBytes = utf8.encode(payloadString);

    if (kDebugMode) {
      debugPrint('BLE ADVERTISE: Transmitting ${payloadBytes.length} bytes for ${alert.sosId}');
    }

    try {
      final advertiseData = AdvertiseData(
        serviceUuid: customServiceUuid,
        manufacturerId: manufacturerId,
        manufacturerData: Uint8List.fromList(payloadBytes),
      );

      await _blePeripheral.start(advertiseData: advertiseData);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('BLE ADVERTISE ERROR: Failed to broadcast SOS packet over BLE ($e)');
      }
    }
  }

  /// Stop current scan subscription
  static Future<void> stopScanner() async {
    _isScanning = false;
    await _scanSubscription?.cancel();
    _scanSubscription = null;
    await FlutterBluePlus.stopScan();
  }

  /// Stop BLE advertising
  static Future<void> stopAdvertising() async {
    _isAdvertising = false;
    try {
      await _blePeripheral.stop();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('BLE STOP ADVERTISE ERROR: Failed to halt BLE advertising ($e)');
      }
    }
  }
}
