import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:trailguide_app/services/database_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('hive_test_');
    await DatabaseService.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('Local map storage save, retrieve, check, and delete operations', () async {
    const testMapId = 'test_sector_01';
    const testGeoJson = '{"type":"FeatureCollection","name":"Test_Sector","features":[]}';

    // 1. Initially should not have the map
    expect(DatabaseService.hasMap(testMapId), isFalse);
    expect(DatabaseService.getMap(testMapId), isNull);

    // 2. Save map locally
    await DatabaseService.saveMap(testMapId, testGeoJson);

    // 3. Verify it is stored and retrievable
    expect(DatabaseService.hasMap(testMapId), isTrue);
    expect(DatabaseService.getMap(testMapId), equals(testGeoJson));
    expect(DatabaseService.getAllMapKeys(), contains(testMapId));

    // 4. Delete map
    await DatabaseService.deleteMap(testMapId);

    // 5. Verify deletion
    expect(DatabaseService.hasMap(testMapId), isFalse);
    expect(DatabaseService.getMap(testMapId), isNull);
    expect(DatabaseService.getAllMapKeys(), isNot(contains(testMapId)));
  });
}
