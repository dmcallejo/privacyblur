import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:privacyblur/resources/localization/keys.dart';
import 'package:privacyblur/src/utils/translate.dart';
import 'package:privacyblur/src/widgets/app_bar_icon_button_builder.dart';
import 'package:privacyblur/src/widgets/theme/icons_provider.dart';
import 'package:privacyblur/src/widgets/theme/theme_provider.dart';

/// Save and share buttons of the app bar.
class ExportActions extends StatelessWidget {
  /// share_plus cannot hand over files on Linux
  static final bool isShareSupported = !Platform.isLinux;

  final bool showSave;
  final bool showShare;
  final bool enabled;
  final VoidCallback onSave;

  /// gets the place of the button on the screen, to anchor the share sheet
  final void Function(Rect? origin) onShare;

  const ExportActions(
      {required this.showSave,
      required this.showShare,
      required this.enabled,
      required this.onSave,
      required this.onShare,
      Key? key})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.appBarToolColor(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showSave)
          AppBarIconButtonBuilder.build(
              color: color,
              icon: AppIcons.save,
              label: translate(Keys.Buttons_Save),
              onPressed: enabled ? onSave : null),
        if (showShare)
          Builder(
              builder: (context) => AppBarIconButtonBuilder.build(
                  color: color,
                  icon: AppIcons.share,
                  label: translate(Keys.Buttons_Share),
                  onPressed:
                      enabled ? () => onShare(_globalRect(context)) : null)),
      ],
    );
  }

  Rect? _globalRect(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }
}
