import 'package:food_app/config/api_config.dart';

/// Saved chats are kept per server.
///
/// The test API and production each have their own database, and both can
/// use request number 9. The phone must not treat those as the same chat.
String get chatStoreScope {
  final host = Uri.tryParse(baseApiUrl)?.host ?? 'api';
  return host.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
}
