import 'dart:convert';

class EmergencyAlertModel {
  final String sosId;
  final String senderDeviceId;
  final String? relayDeviceId;
  final double latitude;
  final double longitude;
  final double? altitude;
  final int hopCount;
  final DateTime timestamp;
  final String status;
  final bool isSynced;

  EmergencyAlertModel({
    required this.sosId,
    required this.senderDeviceId,
    this.relayDeviceId,
    required this.latitude,
    required this.longitude,
    this.altitude,
    this.hopCount = 0,
    required this.timestamp,
    this.status = 'ACTIVE',
    this.isSynced = false,
  });

  /// Convert model to Backend API JSON format matching POST /api/sos/relay
  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = {
      'sosId': sosId,
      'senderDeviceId': senderDeviceId,
      'location': {
        'type': 'Point',
        'coordinates': [longitude, latitude], // GeoJSON order: [lng, lat]
      },
      'hopCount': hopCount,
      'timestamp': timestamp.toIso8601String(),
      'status': status,
    };

    if (relayDeviceId != null && relayDeviceId!.isNotEmpty) {
      data['relayDeviceId'] = relayDeviceId;
    }
    if (altitude != null) {
      data['altitude'] = altitude;
    }

    return data;
  }

  /// Create model instance from Backend API JSON or Map
  factory EmergencyAlertModel.fromJson(Map<String, dynamic> json) {
    List<dynamic>? coords = json['location']?['coordinates'];
    return EmergencyAlertModel(
      sosId: json['sosId'] ?? '',
      senderDeviceId: json['senderDeviceId'] ?? '',
      relayDeviceId: json['relayDeviceId'],
      latitude: coords != null && coords.length >= 2
          ? (coords[1] as num).toDouble()
          : (json['latitude'] as num? ?? 0.0).toDouble(),
      longitude: coords != null && coords.length >= 2
          ? (coords[0] as num).toDouble()
          : (json['longitude'] as num? ?? 0.0).toDouble(),
      altitude: json['altitude'] != null ? (json['altitude'] as num).toDouble() : null,
      hopCount: json['hopCount'] as int? ?? 0,
      timestamp: json['timestamp'] != null
          ? DateTime.parse(json['timestamp'].toString())
          : DateTime.now(),
      status: json['status'] ?? 'ACTIVE',
      isSynced: json['isSynced'] ?? false,
    );
  }

  /// Map representation for local Hive DB storage
  Map<String, dynamic> toHiveMap() {
    return {
      'sosId': sosId,
      'senderDeviceId': senderDeviceId,
      'relayDeviceId': relayDeviceId,
      'latitude': latitude,
      'longitude': longitude,
      'altitude': altitude,
      'hopCount': hopCount,
      'timestamp': timestamp.toIso8601String(),
      'status': status,
      'isSynced': isSynced,
    };
  }

  /// Create model instance from local Hive DB map
  factory EmergencyAlertModel.fromHiveMap(Map<dynamic, dynamic> map) {
    return EmergencyAlertModel(
      sosId: map['sosId'] as String,
      senderDeviceId: map['senderDeviceId'] as String,
      relayDeviceId: map['relayDeviceId'] as String?,
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      altitude: map['altitude'] != null ? (map['altitude'] as num).toDouble() : null,
      hopCount: (map['hopCount'] as num).toInt(),
      timestamp: DateTime.parse(map['timestamp'] as String),
      status: map['status'] as String? ?? 'ACTIVE',
      isSynced: map['isSynced'] as bool? ?? false,
    );
  }

  /// Serialize model to compact string payload for BLE advertising bytes
  String toBlePayloadString() {
    final data = {
      'id': sosId,
      'src': senderDeviceId,
      'rel': relayDeviceId ?? '',
      'lat': double.parse(latitude.toStringAsFixed(5)),
      'lng': double.parse(longitude.toStringAsFixed(5)),
      'alt': altitude != null ? double.parse(altitude!.toStringAsFixed(1)) : 0,
      'hop': hopCount,
      'ts': timestamp.millisecondsSinceEpoch,
    };
    return jsonEncode(data);
  }

  /// Parse model from BLE advertising string payload
  static EmergencyAlertModel? fromBlePayloadString(String payloadStr, String currentRelayDeviceId) {
    try {
      final data = jsonDecode(payloadStr) as Map<String, dynamic>;
      return EmergencyAlertModel(
        sosId: data['id'] as String,
        senderDeviceId: data['src'] as String,
        relayDeviceId: currentRelayDeviceId,
        latitude: (data['lat'] as num).toDouble(),
        longitude: (data['lng'] as num).toDouble(),
        altitude: (data['alt'] as num).toDouble() != 0 ? (data['alt'] as num).toDouble() : null,
        hopCount: (data['hop'] as num).toInt(),
        timestamp: DateTime.fromMillisecondsSinceEpoch(data['ts'] as int),
        status: 'ACTIVE',
        isSynced: false,
      );
    } catch (e) {
      return null;
    }
  }

  /// Copy instance with updated values (e.g. incremented hop count or synced flag)
  EmergencyAlertModel copyWith({
    String? relayDeviceId,
    int? hopCount,
    bool? isSynced,
    String? status,
  }) {
    return EmergencyAlertModel(
      sosId: sosId,
      senderDeviceId: senderDeviceId,
      relayDeviceId: relayDeviceId ?? this.relayDeviceId,
      latitude: latitude,
      longitude: longitude,
      altitude: altitude,
      hopCount: hopCount ?? this.hopCount,
      timestamp: timestamp,
      status: status ?? this.status,
      isSynced: isSynced ?? this.isSynced,
    );
  }
}
