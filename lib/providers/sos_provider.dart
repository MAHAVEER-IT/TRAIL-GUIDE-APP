import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../models/emergency_alert_model.dart';
import '../services/database_service.dart';
import '../services/location_service.dart';
import '../services/ble_mesh_service.dart';
import '../services/sync_service.dart';
import '../services/permission_service.dart';

class SosProvider extends ChangeNotifier {
  bool _isInitialized = false;
  bool _isAdvertising = false;
  bool _isScanning = false;
  final bool _isOnline = false;
  bool _isProcessingSos = false;
  String? _acknowledgedSosId;
  String? _acknowledgedBy;

  EmergencyAlertModel? _activeAlert;
  List<EmergencyAlertModel> _cachedAlerts = [];
  final List<String> _terminalLogs = [];

  bool get isInitialized => _isInitialized;
  bool get isAdvertising => _isAdvertising;
  bool get isScanning => _isScanning;
  bool get isOnline => _isOnline;
  bool get isProcessingSos => _isProcessingSos;
  EmergencyAlertModel? get activeAlert => _activeAlert;
  List<EmergencyAlertModel> get cachedAlerts => _cachedAlerts;
  List<String> get terminalLogs => List.unmodifiable(_terminalLogs);
  String? get acknowledgedSosId => _acknowledgedSosId;
  String? get acknowledgedBy => _acknowledgedBy;
  bool get activeAlertAcknowledged =>
      _activeAlert != null && _acknowledgedSosId == _activeAlert!.sosId;
  String get deviceId => BleMeshService.deviceId;

  int get unsyncedCount => _cachedAlerts.where((a) => !a.isSynced).length;
  int get syncedCount => _cachedAlerts.where((a) => a.isSynced).length;

  /// Initialize Hive DB, request BLE & Location permissions, connectivity listeners, and BLE background mesh scanner
  Future<void> initServices() async {
    if (_isInitialized) return;

    _addLog("SYSTEM: Initializing TrailGuide Off-Grid Emergency SOS Node...");
    await DatabaseService.init();
    _refreshCachedAlerts();

    // Request runtime Bluetooth & Location system permissions
    _addLog(
      "SYSTEM: Prompting user for Bluetooth & Location system permissions...",
    );
    final granted = await PermissionService.requestAllPermissions();
    final bluetoothReady =
        granted && await BleMeshService.ensureBluetoothEnabled();
    if (bluetoothReady) {
      _addLog("PERMISSIONS: Bluetooth & Location permissions granted!");
    } else {
      _addLog(
        "BLUETOOTH OFF: Allow the Android Bluetooth prompt, then retry SOS.",
      );
    }

    // Start auto-sync listener when internet becomes available
    SyncService.startAutoSyncListener(
      onSyncLog: (msg) {
        _addLog(msg);
        _refreshCachedAlerts();
      },
    );

    // Start BLE mesh scanner listener
    await BleMeshService.startMeshScanner(
      onAlertReceived: (alert, msg) {
        _addLog(msg);
        _refreshCachedAlerts();
      },
      onAcknowledged: (sosId, receiverId) {
        _acknowledgedSosId = sosId;
        _acknowledgedBy = receiverId;
        _addLog(
          "DELIVERY ACK: $sosId was received by nearby node $receiverId.",
        );
        notifyListeners();
      },
    );

    _isScanning = BleMeshService.isScanning;
    _isInitialized = true;
    _addLog(
      "MESH NETWORK: Continuous background BLE scanner active on ID: $deviceId",
    );
    notifyListeners();
  }

  /// Trigger emergency SOS distress beacon
  Future<bool> dispatchEmergencySos() async {
    _isProcessingSos = true;
    notifyListeners();

    // Ensure permissions are active
    final permissionsGranted = await PermissionService.requestAllPermissions();
    final bluetoothReady =
        permissionsGranted && await BleMeshService.ensureBluetoothEnabled();
    if (!bluetoothReady) {
      _addLog(
        "SOS ERROR: Bluetooth is off or unavailable. Approve the system Bluetooth prompt and retry.",
      );
      _isProcessingSos = false;
      notifyListeners();
      return false;
    }

    _addLog("SOS DISPATCHER: Requesting high-accuracy GPS satellite fix...");
    final Position? position = await LocationService.getCurrentPosition();

    if (position == null) {
      _addLog(
        "SOS ERROR: Failed to acquire GPS position fix. Enable Location permissions.",
      );
      _isProcessingSos = false;
      notifyListeners();
      return false;
    }

    final String sosId =
        'SOS-${deviceId.replaceAll('DEV-', '')}-${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}';

    final alert = EmergencyAlertModel(
      sosId: sosId,
      senderDeviceId: deviceId,
      latitude: position.latitude,
      longitude: position.longitude,
      altitude: position.altitude,
      hopCount: 0,
      timestamp: DateTime.now(),
      status: 'ACTIVE',
      isSynced: false,
    );

    await DatabaseService.saveAlert(alert);
    _activeAlert = alert;
    _acknowledgedSosId = null;
    _acknowledgedBy = null;
    _isAdvertising = true;
    _isProcessingSos = false;

    _addLog(
      "SOS ACTIVATED: Broadcasting encrypted distress packet $sosId over BLE advertising!",
    );
    _addLog(
      "GPS FIX: Lat: ${position.latitude.toStringAsFixed(5)} | Lng: ${position.longitude.toStringAsFixed(5)} | Alt: ${position.altitude.toStringAsFixed(1)}m",
    );

    final started = await BleMeshService.broadcastSosAlert(alert);
    if (!started) {
      _isAdvertising = false;
      _addLog(
        "SOS ERROR: Android refused BLE advertising. Keep Bluetooth on and retry.",
      );
    }
    _refreshCachedAlerts();

    // Trigger immediate gateway sync check if online
    SyncService.flushOfflineCache(
      onSyncLog: (msg) {
        _addLog(msg);
        _refreshCachedAlerts();
      },
    );

    notifyListeners();
    return started;
  }

  /// Cancel active emergency distress beacon
  Future<void> cancelEmergencySos() async {
    if (_activeAlert != null) {
      final resolvedAlert = _activeAlert!.copyWith(status: 'RESOLVED');
      await DatabaseService.saveAlert(resolvedAlert);
      _addLog(
        "SOS CANCELLED: Deactivated distress beacon for ${_activeAlert!.sosId}",
      );
    }

    await BleMeshService.stopAdvertising();
    _isAdvertising = false;
    _activeAlert = null;
    _refreshCachedAlerts();
    notifyListeners();
  }

  /// Manually force internet gateway synchronization
  Future<void> forceInternetSync() async {
    _addLog("MANUAL GATEWAY SYNC: User initiated HTTP cache flush...");
    final count = await SyncService.flushOfflineCache(
      onSyncLog: (msg) {
        _addLog(msg);
      },
    );
    _refreshCachedAlerts();
    if (count > 0) {
      _addLog(
        "MANUAL GATEWAY SYNC: Successfully flushed $count alert(s) to backend API!",
      );
    }
  }

  /// Refresh local alerts list from Hive
  void _refreshCachedAlerts() {
    _cachedAlerts = DatabaseService.getAllAlerts();
    notifyListeners();
  }

  /// Add log entry to terminal feed
  void _addLog(String logMessage) {
    final timestamp = DateTime.now().toIso8601String().substring(11, 19);
    _terminalLogs.insert(0, "[$timestamp] $logMessage");
    if (_terminalLogs.length > 100) {
      _terminalLogs.removeLast();
    }
    notifyListeners();
  }

  void clearLogs() {
    _terminalLogs.clear();
    notifyListeners();
  }
}
