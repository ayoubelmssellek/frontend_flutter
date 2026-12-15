import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:food_app/models/support_link.dart';
import 'package:food_app/providers/support_links_provider.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/support_link_launcher.dart';

/// Linktree-style contact page. Links come from the dashboard.
class ContactSupportPage extends ConsumerWidget {
  const ContactSupportPage({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const ContactSupportPage(),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(supportLinksProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F5),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: black,
        title: Text(
          'contact_support.title'.tr(),
          style: const TextStyle(
            color: black,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => _EmptyState(
            message: 'contact_support.load_failed'.tr(),
            onRetry: () => ref.invalidate(supportLinksProvider),
          ),
          data: (links) {
            if (links.isEmpty) {
              return _EmptyState(
                message: 'contact_support.empty'.tr(),
                onRetry: () => ref.invalidate(supportLinksProvider),
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
              children: [
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      color: primaryYellow,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: black.withValues(alpha: 0.08),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.support_agent_rounded,
                      size: 42,
                      color: black,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'contact_support.customer_support'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: black,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'contact_support.pick_channel'.tr(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: greyText,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 28),
                for (final link in links) ...[
                  _SupportLinkButton(link: link),
                  const SizedBox(height: 12),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SupportLinkButton extends StatelessWidget {
  const _SupportLinkButton({required this.link});

  final SupportLink link;

  @override
  Widget build(BuildContext context) {
    final style = _platformStyle(link.platform);
    return Material(
      color: white,
      borderRadius: BorderRadius.circular(16),
      elevation: 0,
      child: InkWell(
        onTap: () async {
          final ok = await launchSupportLink(link);
          if (!ok && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('contact_support.open_failed'.tr())),
            );
          }
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: lightGrey),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: style.bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: FaIcon(
                    style.icon,
                    color: style.fg,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  link.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: black,
                  ),
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 14,
                color: greyText.withValues(alpha: 0.7),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlatformStyle {
  const _PlatformStyle({
    required this.icon,
    required this.bg,
    required this.fg,
  });

  /// Font Awesome 11 icons are `FaIconData`, not Material `IconData`
  /// (Flutter 3.50 made `IconData` final, so FA stopped subclassing it).
  final FaIconData icon;
  final Color bg;
  final Color fg;
}

_PlatformStyle _platformStyle(String platform) {
  switch (platform) {
    case 'instagram':
      return const _PlatformStyle(
        icon: FontAwesomeIcons.instagram,
        bg: Color(0xFFFCE7F3),
        fg: Color(0xFFE1306C),
      );
    case 'whatsapp':
      return const _PlatformStyle(
        icon: FontAwesomeIcons.whatsapp,
        bg: Color(0xFFDCFCE7),
        fg: Color(0xFF25D366),
      );
    case 'phone':
      return const _PlatformStyle(
        icon: FontAwesomeIcons.phone,
        bg: Color(0xFFE0F2FE),
        fg: Color(0xFF0284C7),
      );
    case 'email':
      return const _PlatformStyle(
        icon: FontAwesomeIcons.envelope,
        bg: Color(0xFFFEF3C7),
        fg: Color(0xFFD97706),
      );
    case 'facebook':
      return const _PlatformStyle(
        icon: FontAwesomeIcons.facebook,
        bg: Color(0xFFDBEAFE),
        fg: Color(0xFF1877F2),
      );
    case 'tiktok':
      return const _PlatformStyle(
        icon: FontAwesomeIcons.tiktok,
        bg: Color(0xFFF3F4F6),
        fg: Color(0xFF111111),
      );
    case 'youtube':
      return const _PlatformStyle(
        icon: FontAwesomeIcons.youtube,
        bg: Color(0xFFFEE2E2),
        fg: Color(0xFFFF0000),
      );
    case 'x':
      return const _PlatformStyle(
        icon: FontAwesomeIcons.xTwitter,
        bg: Color(0xFFF3F4F6),
        fg: Color(0xFF111111),
      );
    case 'website':
      return const _PlatformStyle(
        icon: FontAwesomeIcons.globe,
        bg: Color(0xFFE0E7FF),
        fg: Color(0xFF4F46E5),
      );
    default:
      return const _PlatformStyle(
        icon: FontAwesomeIcons.link,
        bg: Color(0xFFF3F4F6),
        fg: Color(0xFF374151),
      );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.link_off_rounded, size: 48, color: greyText),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: greyText, fontSize: 15, height: 1.4),
            ),
            const SizedBox(height: 20),
            TextButton(
              onPressed: onRetry,
              child: Text('common.retry'.tr()),
            ),
          ],
        ),
      ),
    );
  }
}
