import 'package:flutter/services.dart' show rootBundle;
import 'package:hive_flutter/hive_flutter.dart';
import '../models/emergency_alert_model.dart';

class DatabaseService {
  static const String boxName = 'emergency_alerts';
  static const String mapBoxName = 'cached_maps';
  static Box? _box;
  static Box? _mapBox;

  /// Initialize Hive DB and open the alerts & cached maps storage boxes
  static Future<void> init([String? customPath]) async {
    if (customPath != null) {
      Hive.init(customPath);
    } else {
      await Hive.initFlutter();
    }

    if (!Hive.isBoxOpen(boxName)) {
      _box = await Hive.openBox(boxName);
    } else {
      _box = Hive.box(boxName);
    }

    if (!Hive.isBoxOpen(mapBoxName)) {
      _mapBox = await Hive.openBox(mapBoxName);
    } else {
      _mapBox = Hive.box(mapBoxName);
    }

    // Seed default offline maps from assets if cache is empty
    await _seedDefaultOfflineMaps();
  }

  static Future<void> _seedDefaultOfflineMaps() async {
    try {
      if (_mapBox != null && _mapBox!.isEmpty) {
        try {
          final seceData = await rootBundle.loadString('assets/data/sec-campus.geojson');
          await _mapBox!.put('sec_campus_v1', seceData);
        } catch (_) {}

        try {
          final sumatraData = await rootBundle.loadString('assets/data/sumatra-jungle.geojson');
          await _mapBox!.put('sumatra-jungle', sumatraData);
        } catch (_) {}

        await _mapBox!.flush();
      }
    } catch (_) {
      // Non-fatal if seeding fails
    }
  }

  static Box get box {
    if (_box == null || !_box!.isOpen) {
      if (Hive.isBoxOpen(boxName)) {
        _box = Hive.box(boxName);
      } else {
        throw Exception('DatabaseService is not initialized. Call init() first.');
      }
    }
    return _box!;
  }

  static Box get mapBox {
    if (_mapBox == null || !_mapBox!.isOpen) {
      if (Hive.isBoxOpen(mapBoxName)) {
        _mapBox = Hive.box(mapBoxName);
      } else {
        throw Exception('Map storage is not initialized. Call init() first.');
      }
    }
    return _mapBox!;
  }

  /// Save raw GeoJSON vector map data locally
  static Future<void> saveMap(String mapId, String geoJsonString) async {
    await mapBox.put(mapId, geoJsonString);
    await mapBox.flush();
  }

  /// Retrieve locally cached map GeoJSON string
  static String? getMap(String mapId) {
    try {
      if (_mapBox != null && _mapBox!.isOpen) {
        final dynamic data = _mapBox!.get(mapId);
        return data is String ? data : null;
      }
      if (Hive.isBoxOpen(mapBoxName)) {
        final dynamic data = Hive.box(mapBoxName).get(mapId);
        return data is String ? data : null;
      }
    } catch (_) {}
    return null;
  }

  /// Check if a map is already cached locally
  static bool hasMap(String mapId) {
    try {
      if (_mapBox != null && _mapBox!.isOpen) {
        return _mapBox!.containsKey(mapId);
      }
      if (Hive.isBoxOpen(mapBoxName)) {
        return Hive.box(mapBoxName).containsKey(mapId);
      }
    } catch (_) {}
    return false;
  }

  /// Get list of all cached map IDs
  static List<String> getAllMapKeys() {
    try {
      if (_mapBox != null && _mapBox!.isOpen) {
        return _mapBox!.keys.map((k) => k.toString()).toList();
      }
      if (Hive.isBoxOpen(mapBoxName)) {
        return Hive.box(mapBoxName).keys.map((k) => k.toString()).toList();
      }
    } catch (_) {}
    return [];
  }

  /// Delete cached map
  static Future<void> deleteMap(String mapId) async {
    await mapBox.delete(mapId);
    await mapBox.flush();
  }

  /// Save or update an emergency alert in Hive.
  /// Deduplicates on `sosId`: if existing alert has lower hopCount, keeps the lower hopCount.
  static Future<bool> saveAlert(EmergencyAlertModel alert) async {
    final existingMap = box.get(alert.sosId);
    if (existingMap != null) {
      final existingAlert = EmergencyAlertModel.fromHiveMap(existingMap);
      // If already stored and incoming hopCount is greater or equal, ignore to prevent loops
      if (alert.hopCount >= existingAlert.hopCount) {
        return false; // Duplicate ignored
      }
    }

    await box.put(alert.sosId, alert.toHiveMap());
    await box.flush();
    return true; // Saved new or updated lower-hop alert
  }

  /// Check if an `sosId` is already cached in local database
  static bool hasAlert(String sosId) {
    return box.containsKey(sosId);
  }

  /// Retrieve all unsynced distress payloads queued for gateway transmission
  static List<EmergencyAlertModel> getUnsyncedAlerts() {
    final List<EmergencyAlertModel> unsynced = [];
    for (var key in box.keys) {
      final map = box.get(key);
      if (map != null) {
        final alert = EmergencyAlertModel.fromHiveMap(map);
        if (!alert.isSynced) {
          unsynced.add(alert);
        }
      }
    }
    return unsynced;
  }

  /// Mark a list of `sosId` records as successfully uploaded/synced
  static Future<void> markAlertsAsSynced(List<String> sosIds) async {
    for (String id in sosIds) {
      final map = box.get(id);
      if (map != null) {
        final alert = EmergencyAlertModel.fromHiveMap(map);
        final updatedAlert = alert.copyWith(isSynced: true);
        await box.put(id, updatedAlert.toHiveMap());
      }
    }
    await box.flush();
  }

  /// Get all stored emergency alerts for UI dashboard display
  static List<EmergencyAlertModel> getAllAlerts() {
    final List<EmergencyAlertModel> alerts = [];
    for (var key in box.keys) {
      final map = box.get(key);
      if (map != null) {
        alerts.add(EmergencyAlertModel.fromHiveMap(map));
      }
    }
    // Sort descending by timestamp
    alerts.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return alerts;
  }

  /// Clear all stored alerts (for testing/debug reset)
  static Future<void> clearAll() async {
    await box.clear();
  }
}
