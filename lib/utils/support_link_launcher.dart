import 'package:food_app/models/support_link.dart';
import 'package:food_app/utils/phone_call.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a dashboard-managed support link in the matching app / browser.
Future<bool> launchSupportLink(SupportLink link) async {
  final platform = link.platform;
  final value = link.value.trim();
  if (value.isEmpty) return false;

  switch (platform) {
    case 'phone':
      return launchPhoneCall(value);
    case 'email':
      return _launchUri(Uri(
        scheme: 'mailto',
        path: value,
      ));
    case 'whatsapp':
      return _launchUri(Uri.parse('https://wa.me/${_digitsOnly(value)}'));
    case 'instagram':
      return _launchUri(_instagramUri(value));
    case 'facebook':
      return _launchUri(_httpsOrComplete(value, 'https://www.facebook.com/'));
    case 'tiktok':
      return _launchUri(_httpsOrComplete(value, 'https://www.tiktok.com/@'));
    case 'youtube':
      return _launchUri(_httpsOrComplete(value, 'https://www.youtube.com/'));
    case 'x':
      return _launchUri(_httpsOrComplete(value, 'https://x.com/'));
    case 'website':
    case 'custom':
    default:
      return _launchUri(_ensureHttp(value));
  }
}

Future<bool> _launchUri(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

String _digitsOnly(String value) =>
    value.replaceAll(RegExp(r'[^\d]'), '');

Uri _instagramUri(String value) {
  if (value.startsWith('http://') || value.startsWith('https://')) {
    return Uri.parse(value);
  }
  final handle = value.replaceFirst(RegExp(r'^@'), '');
  return Uri.parse('https://instagram.com/$handle');
}

Uri _httpsOrComplete(String value, String prefix) {
  if (value.startsWith('http://') || value.startsWith('https://')) {
    return Uri.parse(value);
  }
  final cleaned = value.replaceFirst(RegExp(r'^@'), '');
  return Uri.parse('$prefix$cleaned');
}

Uri _ensureHttp(String value) {
  if (value.startsWith('http://') || value.startsWith('https://')) {
    return Uri.parse(value);
  }
  return Uri.parse('https://$value');
}
