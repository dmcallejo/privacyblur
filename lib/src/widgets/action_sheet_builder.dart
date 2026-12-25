import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:privacyblur/src/widgets/theme/theme_provider.dart';

class ActionSheetItem<T> {
  final T value;
  final IconData icon;
  final String title;

  const ActionSheetItem(
      {required this.value, required this.icon, required this.title});
}

class AppActionSheetBuilder {
  /// Returns the value of the chosen item, or null when dismissed.
  static Future<T?> build<T>(
    BuildContext context, {
    required List<ActionSheetItem<T>> items,
    required String cancelTitle,
  }) {
    if (AppTheme.isCupertino) {
      return showCupertinoModalPopup<T>(
          context: context,
          builder: (BuildContext context) => CupertinoActionSheet(
                actions: [
                  for (final item in items)
                    CupertinoActionSheetAction(
                        onPressed: () => Navigator.of(context).pop(item.value),
                        child: Text(item.title)),
                ],
                cancelButton: CupertinoActionSheetAction(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(cancelTitle)),
              ));
    }
    return showModalBottomSheet<T>(
        context: context,
        builder: (BuildContext context) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final item in items)
                    ListTile(
                        leading: Icon(item.icon),
                        title: Text(item.title),
                        onTap: () => Navigator.of(context).pop(item.value)),
                ],
              ),
            ));
  }
}
