import 'dart:async';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'database_service.dart';

class SyncService {
  static const String backendUrl = "https://trail-guide-pearl.vercel.app/api/sos/relay";
  static const String apiKeySecret = "trail_guide_offgrid_secret_key_2026";

  static StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  static bool _isSyncing = false;

  /// Start monitoring internet connectivity for auto-flushing offline Hive cache
  static void startAutoSyncListener({
    required Function(String statusMessage) onSyncLog,
  }) {
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((results) async {
      final hasInternet = results.any((r) =>
          r == ConnectivityResult.wifi ||
          r == ConnectivityResult.mobile ||
          r == ConnectivityResult.ethernet);

      if (hasInternet && !_isSyncing) {
        onSyncLog("GATEWAY SYNC: Network connectivity detected! Flushing offline cache...");
        await flushOfflineCache(onSyncLog: onSyncLog);
      }
    });
  }

  /// Transmit all unsynced distress payloads to the backend API route
  static Future<int> flushOfflineCache({
    Function(String statusMessage)? onSyncLog,
  }) async {
    if (_isSyncing) return 0;
    _isSyncing = true;

    try {
      final unsyncedAlerts = DatabaseService.getUnsyncedAlerts();
      if (unsyncedAlerts.isEmpty) {
        onSyncLog?.call("GATEWAY SYNC: No unsynced offline payloads in cache.");
        _isSyncing = false;
        return 0;
      }

      onSyncLog?.call("GATEWAY SYNC: Transmitting ${unsyncedAlerts.length} payload(s) to $backendUrl...");

      final payloadBody = jsonEncode(unsyncedAlerts.map((a) => a.toJson()).toList());

      final response = await http.post(
        Uri.parse(backendUrl),
        headers: {
          'Content-Type': 'application/json',
          'x-api-key': apiKeySecret,
          'Authorization': 'Bearer $apiKeySecret',
        },
        body: payloadBody,
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200 || response.statusCode == 201) {
        final resData = jsonDecode(response.body) as Map<String, dynamic>;
        final List<dynamic> syncedIds = resData['syncedIds'] ?? [];

        // Mark successfully uploaded records in Hive
        await DatabaseService.markAlertsAsSynced(syncedIds.cast<String>());

        onSyncLog?.call(
          "GATEWAY SYNC SUCCESS: Transmitted ${syncedIds.length} alert(s) to MongoDB Cluster!",
        );

        _isSyncing = false;
        return syncedIds.length;
      } else {
        onSyncLog?.call(
          "GATEWAY SYNC FAILED: Server returned status ${response.statusCode} | ${response.body}",
        );
      }
    } catch (e) {
      onSyncLog?.call("GATEWAY SYNC ERROR: Failed to reach remote backend endpoint ($e)");
    }

    _isSyncing = false;
    return 0;
  }

  /// Stop connectivity listener
  static void dispose() {
    _connectivitySubscription?.cancel();
  }
}
