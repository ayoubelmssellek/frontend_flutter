import 'package:flutter/material.dart';

class AppShadows {
  AppShadows._();

  /// Single elevation tier from DESIGN.md (cards, search bar, dropdowns).
  static const List<BoxShadow> float = [
    BoxShadow(
      color: Color(0x05000000),
      offset: Offset(0, 0),
      blurRadius: 0,
      spreadRadius: 1,
    ),
    BoxShadow(
      color: Color(0x0A000000),
      offset: Offset(0, 2),
      blurRadius: 6,
      spreadRadius: 0,
    ),
    BoxShadow(
      color: Color(0x1A000000),
      offset: Offset(0, 4),
      blurRadius: 8,
      spreadRadius: 0,
    ),
  ];
}
