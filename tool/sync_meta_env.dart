// Sync META_APP_ID / META_CLIENT_TOKEN from .env → iOS + Android native files.
// Usage: dart run tool/sync_meta_env.dart
import 'dart:io';

void main() {
  final root = Directory.current;
  final envFile = File('${root.path}${Platform.pathSeparator}.env');
  if (!envFile.existsSync()) {
    stderr.writeln('Missing .env in ${root.path}');
    exit(1);
  }

  final env = <String, String>{};
  for (final raw in envFile.readAsLinesSync()) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final i = line.indexOf('=');
    if (i <= 0) continue;
    env[line.substring(0, i).trim()] = line.substring(i + 1).trim();
  }

  final appId = (env['META_APP_ID'] ?? '').trim();
  final token = (env['META_CLIENT_TOKEN'] ?? '').trim();

  if (appId.isEmpty || token.isEmpty) {
    stderr.writeln(
      'Fill META_APP_ID and META_CLIENT_TOKEN in .env first, then re-run.',
    );
    exit(1);
  }

  // Android strings.xml
  final androidStrings = File(
    '${root.path}${Platform.pathSeparator}android'
    '${Platform.pathSeparator}app'
    '${Platform.pathSeparator}src'
    '${Platform.pathSeparator}main'
    '${Platform.pathSeparator}res'
    '${Platform.pathSeparator}values'
    '${Platform.pathSeparator}strings.xml',
  );
  androidStrings.writeAsStringSync('''
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <!-- Synced from .env via: dart run tool/sync_meta_env.dart -->
    <string name="facebook_app_id">$appId</string>
    <string name="facebook_client_token">$token</string>
    <string name="fb_login_protocol_scheme">fb$appId</string>
</resources>
''');
  stdout.writeln('Updated ${androidStrings.path}');

  // iOS MetaAds.xcconfig
  final xcconfig = File(
    '${root.path}${Platform.pathSeparator}ios'
    '${Platform.pathSeparator}Flutter'
    '${Platform.pathSeparator}MetaAds.xcconfig',
  );
  xcconfig.writeAsStringSync('''
// Synced from .env via: dart run tool/sync_meta_env.dart
META_APP_ID=$appId
META_CLIENT_TOKEN=$token
FB_URL_SCHEME=fb$appId
''');
  stdout.writeln('Updated ${xcconfig.path}');

  // Patch Info.plist Facebook values (keep other keys intact)
  final plist = File(
    '${root.path}${Platform.pathSeparator}ios'
    '${Platform.pathSeparator}Runner'
    '${Platform.pathSeparator}Info.plist',
  );
  var xml = plist.readAsStringSync();
  xml = _replacePlistString(xml, 'FacebookAppID', appId);
  xml = _replacePlistString(xml, 'FacebookClientToken', token);
  // fb + App ID URL scheme only (do not touch bare "fb")
  xml = xml.replaceAllMapped(
    RegExp(r'<string>fb\d+</string>'),
    (m) => '<string>fb$appId</string>',
  );
  // leftover placeholder
  xml = xml.replaceAll('fbREPLACE_WITH_META_APP_ID', 'fb$appId');
  xml = xml.replaceAll('REPLACE_WITH_META_APP_ID', appId);
  xml = xml.replaceAll('REPLACE_WITH_META_CLIENT_TOKEN', token);
  plist.writeAsStringSync(xml);
  stdout.writeln('Updated ${plist.path}');
  stdout.writeln('Done. Rebuild the app (hot restart is not enough for native Meta SDK).');
}

String _replacePlistString(String xml, String key, String value) {
  final re = RegExp(
    '<key>$key</key>\\s*<string>[^<]*</string>',
  );
  if (!re.hasMatch(xml)) {
    stderr.writeln('Warning: key $key not found in Info.plist');
    return xml;
  }
  return xml.replaceFirst(
    re,
    '<key>$key</key>\n\t\t<string>$value</string>',
  );
}
