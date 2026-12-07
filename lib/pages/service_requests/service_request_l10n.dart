// Hide intl's TextDirection — it collides with Flutter's (dart:ui) and breaks RTL.
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';

/// Service-request copy from `assets/translations/*.json` (`service_requests.*`).
///
/// [fallback] is only used if the JSON key is missing.
/// Service prices are whole dirhams. 34.18 is shown as 34.
String srWholeAmount(num value) => value.round().toString();

String srWholeAmountText(String raw) {
  final n = double.tryParse(raw.trim().replaceAll(',', '.'));
  if (n == null) return raw.trim();
  return n.round().toString();
}

String srTr(
  String key,
  String fallback, {
  BuildContext? context,
  Map<String, String>? namedArgs,
}) {
  try {
    final fullKey = 'service_requests.$key';
    final translated = namedArgs == null
        ? (context != null ? fullKey.tr(context: context) : fullKey.tr())
        : (context != null
            ? fullKey.tr(context: context, namedArgs: namedArgs)
            : fullKey.tr(namedArgs: namedArgs));
    if (translated == fullKey || translated == 'service_requests.$key') {
      return _applyNamed(fallback, namedArgs);
    }
    // Missing-key libraries sometimes echo the dotted path.
    if (translated.startsWith('service_requests.') &&
        !translated.contains(' ') &&
        translated.split('.').length <= 3) {
      return _applyNamed(fallback, namedArgs);
    }
    return translated;
  } catch (_) {
    return _applyNamed(fallback, namedArgs);
  }
}

String _applyNamed(String text, Map<String, String>? namedArgs) {
  if (namedArgs == null || namedArgs.isEmpty) return text;
  var out = text;
  namedArgs.forEach((k, v) {
    out = out.replaceAll('{$k}', v);
  });
  return out;
}

/// Maps English system bodies stored in MySQL to the active locale.
///
/// [isDriver] picks client-only vs driver-only wording for the same event.
String srDisplaySystemMessage(
  String body, {
  BuildContext? context,
  bool isDriver = false,
}) {
  final t = body.trim();
  if (t.startsWith('Driver joined')) {
    return isDriver
        ? srTr(
            'sys_driver_joined_driver',
            'You joined. Send a price offer — chat opens after you both agree.',
            context: context,
          )
        : srTr(
            'sys_driver_joined_client',
            'Driver joined. Wait for their price offer — chat opens after you agree.',
            context: context,
          );
  }

  final accepted = RegExp(
    r'^Quote accepted:\s*(.+?)\s*DH\.',
    caseSensitive: false,
  ).firstMatch(t);
  if (accepted != null) {
    final amount = srWholeAmountText(accepted.group(1)!.trim());
    return isDriver
        ? srTr(
            'sys_quote_accepted_driver',
            'Quote accepted: {amount} DH. Full address unlocked for delivery.',
            context: context,
            namedArgs: {'amount': amount},
          )
        : srTr(
            'sys_quote_accepted_client',
            'Quote accepted: {amount} DH.',
            context: context,
            namedArgs: {'amount': amount},
          );
  }

  if (t.startsWith('Quote declined') || t.startsWith('Quote denied')) {
    return isDriver
        ? srTr(
            'sys_quote_denied_driver',
            'Quote declined. Send a new offer.',
            context: context,
          )
        : srTr(
            'sys_quote_denied_client',
            'Quote declined. The driver can send a new offer.',
            context: context,
          );
  }

  if (t.startsWith('Driver marked as delivered')) {
    return isDriver
        ? srTr(
            'sys_delivered_driver',
            'Marked delivered. Waiting for the client to confirm.',
            context: context,
          )
        : srTr(
            'sys_delivered_client',
            'Driver marked as delivered. Please confirm receipt in the app.',
            context: context,
          );
  }

  if (t.startsWith('Client reported they did not receive')) {
    return srTr(
      'sys_not_received',
      'Client reported they did not receive this request.',
      context: context,
    );
  }

  if (t.startsWith('Request completed')) {
    return srTr(
      'sys_completed',
      'Request completed.',
      context: context,
    );
  }

  if (t.startsWith('Request cancelled') || t == 'Request cancelled') {
    return srTr('sys_cancelled', 'Request cancelled', context: context);
  }

  // Already localized / unknown — keep as-is but caller should set textDirection.
  return body;
}

/// Arabic → RTL layout; English/French → LTR.
TextDirection srTextDirection(BuildContext context) {
  final code = context.locale.languageCode.toLowerCase();
  return code.startsWith('ar') ? TextDirection.rtl : TextDirection.ltr;
}

bool srIsRtl(BuildContext context) =>
    srTextDirection(context) == TextDirection.rtl;

String srStatusLabel(String status) {
  switch (status) {
    case 'open':
      return srTr('status_waiting', 'Waiting');
    case 'claimed':
      return srTr('status_chatting', 'Chatting');
    case 'quoted':
      return srTr('status_offer', 'Offer');
    case 'accepted':
      return srTr('status_in_delivery', 'In delivery');
    case 'delivered':
      return srTr('status_delivered', 'Delivered');
    case 'completed':
      return srTr('status_completed', 'Completed');
    case 'cancelled':
      return srTr('status_cancelled', 'Cancelled');
    default:
      return status;
  }
}

String srStatusLabelShort(String status) {
  switch (status) {
    case 'open':
      return srTr('status_waiting', 'Waiting');
    case 'claimed':
      return srTr('status_chatting', 'Chatting');
    case 'quoted':
      return srTr('status_offer', 'Offer');
    case 'accepted':
      return srTr('status_in_delivery', 'In delivery');
    case 'delivered':
      return srTr('status_delivered', 'Delivered');
    case 'completed':
      return srTr('status_done', 'Done');
    case 'cancelled':
      return srTr('status_cancelled', 'Cancelled');
    default:
      return status;
  }
}

String srChatStatusLabel(String status) {
  switch (status) {
    case 'claimed':
      return srTr('status_chatting', 'Chatting');
    case 'quoted':
      return srTr('status_offer_pending', 'Offer pending');
    case 'accepted':
      return srTr('status_in_delivery', 'In delivery');
    case 'delivered':
      return srTr('status_delivered', 'Delivered');
    case 'completed':
      return srTr('status_completed', 'Completed');
    case 'cancelled':
      return srTr('status_cancelled', 'Cancelled');
    default:
      return status;
  }
}
