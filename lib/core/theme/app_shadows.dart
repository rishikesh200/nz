import 'package:flutter/material.dart';

/// Box shadows for primary/CTA buttons — used on all pages.
/// Figma: stacked shadows 1px→2px→5px→9px→13px.
abstract class AppShadows {
  static const List<BoxShadow> button = [
    BoxShadow(
      color: Color(0x33000000),
      blurRadius: 1,
      offset: Offset(0, 1),
      spreadRadius: 0,
    ),
    BoxShadow(
      color: Color(0x2B000000),
      blurRadius: 2,
      offset: Offset(0, 2),
      spreadRadius: 0,
    ),
    BoxShadow(
      color: Color(0x1A000000),
      blurRadius: 3,
      offset: Offset(0, 5),
      spreadRadius: 0,
    ),
    BoxShadow(
      color: Color(0x08000000),
      blurRadius: 3,
      offset: Offset(0, 9),
      spreadRadius: 0,
    ),
    BoxShadow(
      color: Color(0x00000000),
      blurRadius: 4,
      offset: Offset(0, 13),
      spreadRadius: 0,
    ),
  ];
}
