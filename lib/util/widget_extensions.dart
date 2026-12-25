import 'package:flutter/material.dart';

extension WidgetExtensions on Widget {
  Widget padding(EdgeInsets insets) {
    return Padding(
      padding: insets,
      child: this,
    );
  }

  Widget addVisiblity(bool visible) {
    return AnimatedOpacity(duration: const Duration(milliseconds: 250), opacity: visible ? 1 : 0.10, child: this);
  }
}
