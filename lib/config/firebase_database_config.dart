import 'package:flutter_dotenv/flutter_dotenv.dart';

class FirebaseDatabaseConfig {
  // Realtime Database URL can be configured from .env
  // Example: https://<project>-default-rtdb.<region>.firebasedatabase.app
  static String get databaseUrl {
    final url = dotenv.env['FIREBASE_RTDB_URL'];
    if (url == null || url.trim().isEmpty) {
      // Keep a working default to avoid runtime breaks if env is missing.
      return 'https://uniqque-9ff71-default-rtdb.europe-west1.firebasedatabase.app';
    }
    return url.trim();
  }
}
