import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:trailguide_app/models/emergency_alert_model.dart';

void main() {
  final alert = EmergencyAlertModel(
    sosId: 'SOS-LOCAL-123',
    senderDeviceId: 'DEV-ABC12345',
    latitude: 10.82804,
    longitude: 77.06054,
    altitude: 250.4,
    hopCount: 2,
    timestamp: DateTime(2026, 12, 16),
  );

  test('SOS frame fits legacy BLE advertising and round-trips coordinates', () {
    final frame = alert.toBleFrame();
    expect(frame.length, 22);

    final decoded = EmergencyAlertModel.fromBleFrame(frame);
    expect(decoded, isNotNull);
    expect(decoded!.latitude, closeTo(alert.latitude, 0.00001));
    expect(decoded.longitude, closeTo(alert.longitude, 0.00001));
    expect(decoded.hopCount, alert.hopCount);
  });

  test('corrupt SOS and ACK frames are rejected', () {
    final corruptSos = Uint8List.fromList(alert.toBleFrame())..[8] ^= 0x01;
    expect(EmergencyAlertModel.fromBleFrame(corruptSos), isNull);

    final ack = EmergencyAlertModel.acknowledgementFrame(
      alert.sosId,
      'DEV-PEER',
    );
    expect(
      EmergencyAlertModel.acknowledgedMessageId(ack),
      EmergencyAlertModel.messageIdFor(alert.sosId),
    );
    final corruptAck = Uint8List.fromList(ack)..[3] ^= 0x01;
    expect(EmergencyAlertModel.acknowledgedMessageId(corruptAck), isNull);
  });
}
