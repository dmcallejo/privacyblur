import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:privacyblur/src/widgets/theme/theme_provider.dart';

/// Icon only button for the app bar, [label] is its tooltip and is read by
/// screen readers.
class AppBarIconButtonBuilder {
  static Widget build(
      {Color? color,
      required IconData icon,
      required String label,
      required VoidCallback? onPressed}) {
    if (AppTheme.isCupertino) {
      return Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: onPressed,
            child: Icon(icon, color: color, semanticLabel: label)),
      );
    }
    return IconButton(
        icon: Icon(icon),
        color: color,
        disabledColor: color?.withAlpha(128),
        tooltip: label,
        onPressed: onPressed);
  }
}
