import 'package:flutter/material.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/widgets/home_page/client_floating_nav_bar.dart';

/// Compact coach tip above the bottom nav, arrow aimed at the Chats tab
/// (Instagram / Uber-style nudge — small, dismissible by opening Chats).
class ConfirmChatsNudge extends StatelessWidget {
  const ConfirmChatsNudge({
    super.key,
    required this.message,
    required this.onTap,
    required this.chatsTabIndex,
    required this.tabCount,
  });

  final String message;
  final VoidCallback onTap;

  /// Visual index of Chats in the bottom bar (0-based, LTR item order).
  final int chatsTabIndex;
  final int tabCount;

  /// Soft teal — matches Confirm CTA, contrasts on cream home + white nav.
  static const Color _accent = Color(0xFF0B7A6F);
  static const Color _surface = Color(0xFFE6F4F2);
  static const Color _border = Color(0xFFB7DDD7);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final n = tabCount <= 0 ? 1 : tabCount;
    // BottomNavigationBar mirrors items in RTL — map to screen X from the left.
    final visualFromLeft =
        isRtl ? (n - 1 - chatsTabIndex) : chatsTabIndex;
    final caretCenterX = ClientFloatingNavBar.tabCenterX(
      width: width,
      indexFromLeft: visualFromLeft,
      count: n,
    );

    return Material(
      color: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
            child: GestureDetector(
              onTap: onTap,
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _border),
                  boxShadow: [
                    BoxShadow(
                      color: _accent.withValues(alpha: 0.12),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: _accent.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.task_alt_rounded,
                        size: 16,
                        color: _accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        message,
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 12,
                      color: _accent.withValues(alpha: 0.85),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Full-width caret so X matches the real bottom-nav tab center.
          SizedBox(
            width: width,
            height: 8,
            child: CustomPaint(
              painter: _NudgeCaretPainter(
                color: _surface,
                borderColor: _border,
                centerX: caretCenterX,
              ),
            ),
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _NudgeCaretPainter extends CustomPainter {
  _NudgeCaretPainter({
    required this.color,
    required this.borderColor,
    required this.centerX,
  });

  final Color color;
  final Color borderColor;
  final double centerX;

  @override
  void paint(Canvas canvas, Size size) {
    const caretW = 16.0;
    final left = (centerX - caretW / 2).clamp(0.0, size.width - caretW);
    final path = Path()
      ..moveTo(left, 0)
      ..lineTo(left + caretW / 2, size.height)
      ..lineTo(left + caretW, 0)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _NudgeCaretPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.borderColor != borderColor ||
      oldDelegate.centerX != centerX;
}
