import 'dart:convert';
import 'dart:typed_data';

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
      altitude: json['altitude'] != null
          ? (json['altitude'] as num).toDouble()
          : null,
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
      altitude: map['altitude'] != null
          ? (map['altitude'] as num).toDouble()
          : null,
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

  /// Legacy JSON decoder retained for cached payloads created by older builds.

  /// Parse model from BLE advertising string payload
  static EmergencyAlertModel? fromBlePayloadString(
    String payloadStr,
    String currentRelayDeviceId,
  ) {
    try {
      final data = jsonDecode(payloadStr) as Map<String, dynamic>;
      return EmergencyAlertModel(
        sosId: data['id'] as String,
        senderDeviceId: data['src'] as String,
        relayDeviceId: currentRelayDeviceId,
        latitude: (data['lat'] as num).toDouble(),
        longitude: (data['lng'] as num).toDouble(),
        altitude: (data['alt'] as num).toDouble() != 0
            ? (data['alt'] as num).toDouble()
            : null,
        hopCount: (data['hop'] as num).toInt(),
        timestamp: DateTime.fromMillisecondsSinceEpoch(data['ts'] as int),
        status: 'ACTIVE',
        isSynced: false,
      );
    } catch (e) {
      return null;
    }
  }

  /// A BLE advertisement has a very small payload budget.  JSON is normally
  /// 120+ bytes, while this binary SOS frame is exactly 22 bytes (including a
  /// checksum) and safely fits inside Android's 31 byte legacy advertisement.
  ///
  /// Layout: magic, version/type, message id, origin, latE5, lngE5, altitude,
  /// hop, TTL, CRC16.  Coordinates are still accurate to roughly 1.1 metres.
  Uint8List toBleFrame() {
    final bytes = ByteData(22);
    bytes.setUint8(0, 0x54); // T = TrailGuide
    bytes.setUint8(1, 0x10); // protocol v1, SOS frame
    bytes.setUint32(2, messageIdFor(sosId), Endian.big);
    bytes.setUint16(6, originFor(senderDeviceId), Endian.big);
    bytes.setInt32(8, (latitude * 100000).round(), Endian.big);
    bytes.setInt32(12, (longitude * 100000).round(), Endian.big);
    bytes.setInt16(
      16,
      (altitude ?? 0).round().clamp(-32768, 32767) as int,
      Endian.big,
    );
    bytes.setUint8(18, hopCount.clamp(0, 255) as int);
    bytes.setUint8(19, 8); // bounded relay TTL avoids mesh loops
    bytes.setUint16(20, _crc16(bytes.buffer.asUint8List(0, 20)), Endian.big);
    return bytes.buffer.asUint8List();
  }

  static EmergencyAlertModel? fromBleFrame(Uint8List bytes) {
    if (bytes.length != 22 || bytes[0] != 0x54 || bytes[1] != 0x10) return null;
    final data = ByteData.sublistView(bytes);
    if (_crc16(bytes.sublist(0, 20)) != data.getUint16(20, Endian.big))
      return null;
    final id = data
        .getUint32(2, Endian.big)
        .toRadixString(16)
        .padLeft(8, '0')
        .toUpperCase();
    return EmergencyAlertModel(
      sosId: 'SOS-$id',
      senderDeviceId:
          'NODE-${data.getUint16(6, Endian.big).toRadixString(16).padLeft(4, '0').toUpperCase()}',
      latitude: data.getInt32(8, Endian.big) / 100000,
      longitude: data.getInt32(12, Endian.big) / 100000,
      altitude: data.getInt16(16, Endian.big).toDouble(),
      hopCount: data.getUint8(18),
      timestamp: DateTime.now(),
    );
  }

  static Uint8List acknowledgementFrame(String sosId, String receiverDeviceId) {
    final bytes = ByteData(12);
    bytes.setUint8(0, 0x54);
    bytes.setUint8(1, 0x11); // protocol v1, ACK frame
    bytes.setUint32(2, messageIdFor(sosId), Endian.big);
    bytes.setUint16(6, originFor(receiverDeviceId), Endian.big);
    bytes.setUint16(8, _crc16(bytes.buffer.asUint8List(0, 8)), Endian.big);
    bytes.setUint16(10, 0); // reserved for future gateway receipt state
    return bytes.buffer.asUint8List();
  }

  static int? acknowledgedMessageId(Uint8List bytes) {
    if (bytes.length != 12 || bytes[0] != 0x54 || bytes[1] != 0x11) return null;
    final data = ByteData.sublistView(bytes);
    if (_crc16(bytes.sublist(0, 8)) != data.getUint16(8, Endian.big))
      return null;
    return data.getUint32(2, Endian.big);
  }

  static int messageIdFor(String value) {
    // FNV-1a: stable across devices and avoids sending a long text SOS id.
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash = (hash ^ unit) * 0x01000193 & 0xffffffff;
    }
    return hash;
  }

  static int originFor(String value) => messageIdFor(value) & 0xffff;

  static int _crc16(List<int> data) {
    var crc = 0xffff;
    for (final byte in data) {
      crc ^= byte << 8;
      for (var bit = 0; bit < 8; bit++) {
        crc = (crc & 0x8000) != 0
            ? ((crc << 1) ^ 0x1021) & 0xffff
            : (crc << 1) & 0xffff;
      }
    }
    return crc;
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
