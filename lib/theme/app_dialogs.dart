import 'package:flutter/material.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_radii.dart';
import 'package:food_app/theme/app_shadows.dart';
import 'package:food_app/theme/app_spacing.dart';
import 'package:food_app/theme/app_text_styles.dart';
import 'package:food_app/theme/system_inset.dart';

/// One shared popup style for the whole app.
class AppDialog extends StatelessWidget {
  final String? title;
  final Widget? titleWidget;
  final Widget content;
  final List<Widget>? actions;
  final bool showClose;
  final VoidCallback? onClose;
  final IconData? icon;
  final bool useYellowHeader;
  final EdgeInsetsGeometry? contentPadding;
  final bool barrierDismissible;

  const AppDialog({
    super.key,
    this.title,
    this.titleWidget,
    required this.content,
    this.actions,
    this.showClose = true,
    this.onClose,
    this.icon,
    this.useYellowHeader = false,
    this.contentPadding,
    this.barrierDismissible = true,
  });

  static Future<T?> show<T>({
    required BuildContext context,
    String? title,
    Widget? titleWidget,
    required Widget content,
    List<Widget>? actions,
    bool showClose = true,
    IconData? icon,
    bool useYellowHeader = false,
    bool barrierDismissible = true,
    EdgeInsetsGeometry? contentPadding,
  }) {
    return showDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierColor: AppColors.scrim.withOpacity(0.45),
      builder: (ctx) => AppDialog(
        title: title,
        titleWidget: titleWidget,
        content: content,
        actions: actions,
        showClose: showClose,
        icon: icon,
        useYellowHeader: useYellowHeader,
        contentPadding: contentPadding,
        barrierDismissible: barrierDismissible,
        onClose: barrierDismissible ? () => Navigator.of(ctx).pop() : null,
      ),
    );
  }

  static Future<bool?> confirm({
    required BuildContext context,
    required String title,
    required String message,
    String confirmLabel = 'OK',
    String cancelLabel = 'Cancel',
    bool destructive = false,
    IconData? icon,
  }) {
    return showDialog<bool>(
      context: context,
      barrierColor: AppColors.scrim.withOpacity(0.45),
      builder: (ctx) => AppDialog(
        title: title,
        icon: icon ??
            (destructive
                ? Icons.warning_amber_rounded
                : Icons.help_outline_rounded),
        useYellowHeader: false,
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: AppTextStyles.cairo(
            fontSize: 15,
            color: AppColors.muted,
            height: 1.45,
          ),
        ),
        actions: [
          AppDialogButton(
            label: cancelLabel,
            variant: AppDialogButtonVariant.secondary,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          AppDialogButton(
            label: confirmLabel,
            variant: destructive
                ? AppDialogButtonVariant.destructive
                : AppDialogButtonVariant.primary,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
  }

  /// One logout popup for the whole app (client, driver, admin).
  ///
  /// Pass already-translated labels. [onLogout] returns `true` on success and
  /// must not pop the dialog. [onSuccess] runs after the dialog closes.
  static Future<void> showLogout({
    required BuildContext context,
    required Future<bool> Function() onLogout,
    VoidCallback? onSuccess,
    required String title,
    required String message,
    required String confirmLabel,
    required String cancelLabel,
    required String loadingLabel,
  }) {
    var isLoading = false;

    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: AppColors.scrim.withOpacity(0.45),
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) {
          return AppDialog(
            title: title,
            icon: Icons.logout_rounded,
            showClose: !isLoading,
            onClose: isLoading ? null : () => Navigator.pop(dialogContext),
            content: isLoading
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 48,
                        height: 48,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        loadingLabel,
                        style: AppTextStyles.cairo(
                          fontSize: 15,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  )
                : Text(
                    message,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.cairo(
                      fontSize: 15,
                      color: AppColors.muted,
                      height: 1.45,
                    ),
                  ),
            actions: isLoading
                ? null
                : [
                    AppDialogButton(
                      label: cancelLabel,
                      variant: AppDialogButtonVariant.secondary,
                      onPressed: () => Navigator.pop(dialogContext),
                    ),
                    AppDialogButton(
                      label: confirmLabel,
                      onPressed: () async {
                        setState(() => isLoading = true);
                        var ok = false;
                        try {
                          ok = await onLogout();
                        } catch (_) {
                          ok = false;
                        }
                        if (!dialogContext.mounted) return;
                        Navigator.pop(dialogContext);
                        if (ok) onSuccess?.call();
                      },
                    ),
                  ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      elevation: 0,
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.canvas,
          borderRadius: AppRadii.lgAll,
          boxShadow: AppShadows.float,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null || titleWidget != null || showClose)
              _DialogHeader(
                title: title,
                titleWidget: titleWidget,
                showClose: showClose,
                onClose: onClose ?? () => Navigator.of(context).pop(),
                icon: icon,
                useYellowHeader: useYellowHeader,
              ),
            Padding(
              padding: contentPadding ??
                  const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.base,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  ),
              child: content,
            ),
            if (actions != null && actions!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.lg,
                ),
                child: Row(
                  children: [
                    for (var i = 0; i < actions!.length; i++) ...[
                      if (i > 0) const SizedBox(width: AppSpacing.sm),
                      Expanded(child: actions![i]),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DialogHeader extends StatelessWidget {
  final String? title;
  final Widget? titleWidget;
  final bool showClose;
  final VoidCallback onClose;
  final IconData? icon;
  final bool useYellowHeader;

  const _DialogHeader({
    this.title,
    this.titleWidget,
    required this.showClose,
    required this.onClose,
    this.icon,
    required this.useYellowHeader,
  });

  @override
  Widget build(BuildContext context) {
    final fg = useYellowHeader ? AppColors.onAppBar : AppColors.ink;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 8, 14),
      decoration: BoxDecoration(
        gradient: useYellowHeader ? AppChromeColors.headerGradient : null,
        color: useYellowHeader ? null : Colors.white,
        border: useYellowHeader
            ? null
            : const Border(
                bottom: BorderSide(color: AppColors.hairline),
              ),
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: useYellowHeader
                    ? AppColors.canvas.withOpacity(0.35)
                    : AppColors.primary.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: useYellowHeader ? fg : AppColors.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: titleWidget ??
                Text(
                  title ?? '',
                  style: AppTextStyles.cairo(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
          ),
          if (showClose)
            IconButton(
              onPressed: onClose,
              icon: Icon(Icons.close_rounded, color: fg.withOpacity(0.7)),
            ),
        ],
      ),
    );
  }
}

enum AppDialogButtonVariant { primary, secondary, text, destructive }

class AppDialogButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final AppDialogButtonVariant variant;
  final bool loading;

  const AppDialogButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppDialogButtonVariant.primary,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final child = loading
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
          )
        : Text(label);

    switch (variant) {
      case AppDialogButtonVariant.primary:
        return ElevatedButton(
          onPressed: loading ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.onPrimary,
            minimumSize: const Size(0, 48),
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: AppRadii.smAll),
            textStyle: AppTextStyles.cairo(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.onPrimary,
            ),
          ),
          child: child,
        );
      case AppDialogButtonVariant.destructive:
        return ElevatedButton(
          onPressed: loading ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryActive,
            foregroundColor: AppColors.onPrimary,
            minimumSize: const Size(0, 48),
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: AppRadii.smAll),
            textStyle: AppTextStyles.cairo(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.onPrimary,
            ),
          ),
          child: child,
        );
      case AppDialogButtonVariant.secondary:
        return OutlinedButton(
          onPressed: loading ? null : onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.ink,
            minimumSize: const Size(0, 48),
            side: const BorderSide(color: AppColors.hairline),
            shape: RoundedRectangleBorder(borderRadius: AppRadii.smAll),
            textStyle: AppTextStyles.cairo(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          child: child,
        );
      case AppDialogButtonVariant.text:
        return TextButton(
          onPressed: loading ? null : onPressed,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.muted,
            minimumSize: const Size(0, 48),
            textStyle: AppTextStyles.cairo(
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
          child: child,
        );
    }
  }
}

class AppChromeColors {
  static const LinearGradient headerGradient = LinearGradient(
    colors: [AppColors.appBar, AppColors.appBarAccent],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

/// Shared bottom sheet shell.
class AppBottomSheet extends StatelessWidget {
  final String? title;
  final Widget child;
  final List<Widget>? actions;
  final bool showHandle;
  final bool showClose;

  const AppBottomSheet({
    super.key,
    this.title,
    required this.child,
    this.actions,
    this.showHandle = true,
    this.showClose = true,
  });

  static Future<T?> show<T>({
    required BuildContext context,
    String? title,
    required Widget child,
    List<Widget>? actions,
    bool isScrollControlled = true,
    bool showHandle = true,
    bool showClose = true,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.scrim.withOpacity(0.45),
      builder: (ctx) => AppBottomSheet(
        title: title,
        showHandle: showHandle,
        showClose: showClose,
        actions: actions,
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.canvas,
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.lg)),
        ),
        child: SafeArea(
          top: false,
          minimum: EdgeInsets.only(bottom: systemNavInset(context)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showHandle) ...[
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.hairline,
                    borderRadius: AppRadii.fullAll,
                  ),
                ),
              ],
              if (title != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title!,
                          style: AppTextStyles.cairo(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      if (showClose)
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded, color: AppColors.ink),
                        ),
                    ],
                  ),
                ),
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: child,
              ),
              if (actions != null && actions!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Row(
                    children: [
                      for (var i = 0; i < actions!.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(child: actions![i]),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
