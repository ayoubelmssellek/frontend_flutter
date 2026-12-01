import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:food_app/config/driver_app_migration_config.dart';
import 'package:url_launcher/url_launcher.dart';

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (_) {
    return fallback;
  }
}

Future<void> showDriverDownloadDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final playUrl = DriverAppMigrationConfig.playStoreUrl;
      final appStoreUrl = DriverAppMigrationConfig.appStoreUrl;

      return AlertDialog(
        title: Text(_tr('driver_app_migration.title', 'You are a driver')),
        content: Text(
          _tr(
            'driver_app_migration.subtitle',
            'Download the Uniqque Driver app. Use the same phone number and password.',
          ),
        ),
        actions: [
          if (playUrl.isNotEmpty)
            TextButton(
              onPressed: () async {
                final uri = Uri.tryParse(playUrl);
                if (uri != null) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
              child: Text(
                _tr('driver_app_migration.open_play_store', 'Google Play'),
              ),
            ),
          if (appStoreUrl.isNotEmpty)
            TextButton(
              onPressed: () async {
                final uri = Uri.tryParse(appStoreUrl);
                if (uri != null) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
              child: Text(
                _tr('driver_app_migration.open_app_store', 'App Store'),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(_tr('common.close', 'Close')),
          ),
        ],
      );
    },
  );
}
