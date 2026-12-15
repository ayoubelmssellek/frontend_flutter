import 'package:food_app/models/support_link.dart';
import 'package:food_app/utils/phone_call.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a dashboard-managed support link in the matching app, then the web
/// page if that app is not installed. Same path on iOS and Android.
Future<bool> launchSupportLink(SupportLink link) async {
  final platform = link.platform;
  final value = link.value.trim();
  if (value.isEmpty) return false;

  switch (platform) {
    case 'phone':
      return launchPhoneCall(value);
    case 'email':
      return _launchFirst([
        Uri(scheme: 'mailto', path: value),
      ]);
    case 'whatsapp':
      final digits = _digitsOnly(value);
      if (digits.isEmpty) return false;
      return _launchFirst([
        Uri.parse('whatsapp://send?phone=$digits'),
        Uri.parse('https://wa.me/$digits'),
      ]);
    case 'instagram':
      final handle = _instagramHandle(value);
      return _launchFirst([
        if (handle != null) Uri.parse('instagram://user?username=$handle'),
        _instagramWeb(value, handle),
      ]);
    case 'facebook':
      return _launchFirst([
        _httpsOrComplete(value, 'https://www.facebook.com/'),
      ]);
    case 'tiktok':
      final handle = _socialHandle(value);
      return _launchFirst([
        if (handle != null) Uri.parse('tiktok://user?username=$handle'),
        _httpsOrComplete(value, 'https://www.tiktok.com/@'),
      ]);
    case 'youtube':
      return _launchFirst([
        _httpsOrComplete(value, 'https://www.youtube.com/'),
      ]);
    case 'x':
      final handle = _socialHandle(value);
      return _launchFirst([
        if (handle != null) Uri.parse('twitter://user?screen_name=$handle'),
        _httpsOrComplete(value, 'https://x.com/'),
      ]);
    case 'website':
    case 'custom':
    default:
      return _launchFirst([_ensureHttp(value)]);
  }
}

Future<bool> _launchFirst(List<Uri> uris) async {
  for (final uri in uris) {
    if (await _launchUri(uri)) return true;
  }
  return false;
}

Future<bool> _launchUri(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

String _digitsOnly(String value) => value.replaceAll(RegExp(r'[^\d]'), '');

String? _instagramHandle(String value) {
  if (!_looksLikeUrl(value)) {
    final handle = value.replaceFirst(RegExp(r'^@'), '').trim();
    return handle.isEmpty ? null : handle;
  }
  final parts = _asHttps(value).pathSegments.where((s) => s.isNotEmpty).toList();
  if (parts.isEmpty) return null;
  if (parts.first == 'p' || parts.first == 'reel' || parts.first == 'stories') {
    return null;
  }
  return parts.first;
}

Uri _instagramWeb(String value, String? handle) {
  if (_looksLikeUrl(value)) return _asHttps(value);
  return Uri.parse('https://instagram.com/${handle ?? value}');
}

/// Username when the value is a handle. A full post/page URL stays on https.
String? _socialHandle(String value) {
  if (_looksLikeUrl(value)) return null;
  final handle = value.replaceFirst(RegExp(r'^@'), '').trim();
  return handle.isEmpty ? null : handle;
}

Uri _httpsOrComplete(String value, String prefix) {
  if (_looksLikeUrl(value)) return _asHttps(value);
  final cleaned = value.replaceFirst(RegExp(r'^@'), '');
  return Uri.parse('$prefix$cleaned');
}

Uri _ensureHttp(String value) => _asHttps(value);

bool _looksLikeUrl(String value) {
  final lower = value.toLowerCase();
  return lower.startsWith('http://') ||
      lower.startsWith('https://') ||
      lower.startsWith('www.') ||
      lower.contains('.com') ||
      lower.contains('.app');
}

Uri _asHttps(String value) {
  if (value.startsWith('http://') || value.startsWith('https://')) {
    return Uri.parse(value);
  }
  return Uri.parse('https://$value');
}
