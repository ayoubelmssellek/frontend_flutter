import 'package:flutter/material.dart';

/// Height covered by the system navigation bar.
/// Zero while the keyboard is open, because the keyboard already sits above it.
double systemNavInset(BuildContext context) {
  final mq = MediaQuery.of(context);
  if (mq.viewInsets.bottom > 0) return 0;
  final pad = mq.padding.bottom;
  final view = mq.viewPadding.bottom;
  return pad > view ? pad : view;
}

/// Keyboard height, or the navigation bar when the keyboard is closed.
double sheetBottomInset(BuildContext context) {
  final keyboard = MediaQuery.viewInsetsOf(context).bottom;
  if (keyboard > 0) return keyboard;
  return systemNavInset(context);
}
