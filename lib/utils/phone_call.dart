import 'package:url_launcher/url_launcher.dart';

/// Formats a Morocco-local number for `tel:` and opens the dialer.
Future<bool> launchPhoneCall(String phoneNumber) async {
  final clean = phoneNumber.replaceAll(RegExp(r'[^\d+]'), '');
  if (clean.isEmpty) return false;

  var formatted = clean;
  if (!clean.startsWith('+')) {
    if (clean.startsWith('0')) {
      formatted = '+212${clean.substring(1)}';
    } else {
      formatted = '+212$clean';
    }
  }

  final uri = Uri.parse('tel:$formatted');
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
