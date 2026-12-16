import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

class PermissionService {
  /// Request all required runtime permissions for BLE Mesh Scanning, Advertising, and GPS Location
  static Future<bool> requestAllPermissions() async {
    try {
      // 1. Request GPS Location permissions
      Map<Permission, PermissionStatus> statuses = await [
        Permission.location,
        Permission.locationWhenInUse,
        Permission.bluetoothScan,
        Permission.bluetoothAdvertise,
        Permission.bluetoothConnect,
      ].request();

      final locationGranted =
          statuses[Permission.location]?.isGranted == true ||
          statuses[Permission.locationWhenInUse]?.isGranted == true;

      final bleScanGranted =
          statuses[Permission.bluetoothScan]?.isGranted == true;
      final bleAdvertiseGranted =
          statuses[Permission.bluetoothAdvertise]?.isGranted == true;
      final bleConnectGranted =
          statuses[Permission.bluetoothConnect]?.isGranted == true;

      if (kDebugMode) {
        debugPrint("PERMISSION CHECK:");
        debugPrint("- Location Granted: $locationGranted");
        debugPrint("- BLE Scan Granted: $bleScanGranted");
        debugPrint("- BLE Advertise Granted: $bleAdvertiseGranted");
        debugPrint("- BLE Connect Granted: $bleConnectGranted");
      }

      // A granted location permission alone does not make this a usable BLE
      // node.  Treat the three Android 12+ Bluetooth grants as one capability.
      return locationGranted &&
          bleScanGranted &&
          bleAdvertiseGranted &&
          bleConnectGranted;
    } catch (e) {
      if (kDebugMode) {
        debugPrint("Permission request error: $e");
      }
      return false;
    }
  }
}
