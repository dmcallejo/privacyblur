import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:privacyblur/src/widgets/theme/theme_provider.dart';

/// Removes the working copies of images that the app leaves in its cache.
///
/// The image picker (and the EXIF rotation step) copy the original, unblurred
/// photo into the app's private cache. Nothing else deletes those copies, so
/// they are removed when the editor is closed and when the app starts.
///
/// The blurred copy handed over by the share function is kept a bit longer:
/// the receiving app (for example a mail draft) may still read it after the
/// editor was closed. It is removed on the next share or app start.
class TempCleaner {
  static const _shareDirectoryName = 'privacyblur_share';

  /// Created by the share_plus plugin on Android.
  static const _pluginShareDirectoryName = 'share_plus';

  /// Removes the previously shared picture and returns the directory for the
  /// next one.
  static Future<Directory> emptyShareDirectory() async {
    final Directory directory = await _shareDirectory();
    if (await directory.exists()) await directory.delete(recursive: true);
    return directory.create(recursive: true);
  }

  static Future<Directory> _shareDirectory() async =>
      Directory('${(await getTemporaryDirectory()).path}/$_shareDirectoryName');

  static Future<void> clear({bool keepShared = false}) async {
    try {
      if (AppTheme.isDesktop) {
        // On desktop the temp directory is shared with other programs, only
        // remove what this app wrote itself.
        final Directory shared = await _shareDirectory();
        if (!keepShared && await shared.exists()) {
          await shared.delete(recursive: true);
        }
        return;
      }
      // On Android and iOS the temp directory belongs to this app only.
      await clearDirectory(await getTemporaryDirectory(),
          keepShared: keepShared);
    } catch (err) {
      if (kDebugMode) {
        print(err.toString());
      }
    }
  }

  @visibleForTesting
  static Future<void> clearDirectory(Directory tmp,
      {required bool keepShared}) async {
    if (!await tmp.exists()) return;
    await for (final FileSystemEntity entity in tmp.list()) {
      final String name = entity.uri.pathSegments.lastWhere((s) => s != '');
      if (keepShared &&
          (name == _shareDirectoryName || name == _pluginShareDirectoryName)) {
        continue;
      }
      try {
        await entity.delete(recursive: true);
      } catch (_) {
        // File still in use or already gone: try again next time.
      }
    }
  }
}
