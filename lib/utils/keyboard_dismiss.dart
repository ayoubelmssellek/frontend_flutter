import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Tap outside focused fields to dismiss the keyboard (iOS + Android).
class KeyboardDismissOnTap extends StatelessWidget {
  const KeyboardDismissOnTap({super.key, required this.child});

  final Widget child;

  static void unfocus() {
    FocusManager.instance.primaryFocus?.unfocus();
    // A phone pad often stays up after unfocus. Hide it only if no field
    // took focus, so moving to the next field still opens its keyboard.
    Future<void>.delayed(const Duration(milliseconds: 200), () {
      if (_aTextFieldIsFocused) return;
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    });
  }

  static bool get _aTextFieldIsFocused {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: unfocus,
      behavior: HitTestBehavior.translucent,
      child: child,
    );
  }
}
