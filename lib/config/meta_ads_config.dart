/// Meta (Facebook) App Events — values come from `.env`:
/// `META_APP_ID` and `META_CLIENT_TOKEN`.
///
/// After editing `.env`, run: `dart run tool/sync_meta_env.dart`
/// so iOS Info.plist / Android strings stay in sync for the native SDK.
library;

import 'package:flutter_dotenv/flutter_dotenv.dart';

class MetaAdsConfig {
  MetaAdsConfig._();

  static String get appId =>
      (dotenv.env['META_APP_ID'] ?? '').trim();

  static String get clientToken =>
      (dotenv.env['META_CLIENT_TOKEN'] ?? '').trim();

  static const String displayName = 'Uniqque';

  static bool get isConfigured =>
      appId.isNotEmpty &&
      clientToken.isNotEmpty &&
      !appId.toUpperCase().contains('REPLACE') &&
      !clientToken.toUpperCase().contains('REPLACE');
}
