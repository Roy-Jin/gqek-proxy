import 'package:connectivity_plus/connectivity_plus.dart';

class NetworkStatus {
  NetworkStatus._();

  static Future<bool> isOffline() async {
    try {
      final List<ConnectivityResult> results = await Connectivity()
          .checkConnectivity();
      return results.isEmpty ||
          results.every((ConnectivityResult r) => r == ConnectivityResult.none);
    } catch (_) {
      return false;
    }
  }
}
