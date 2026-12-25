import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as img_tools;
import 'dart:ui' show Rect;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_exif_rotation/flutter_exif_rotation.dart';
import 'package:image/image.dart' as img_external;
import 'package:gal/gal.dart';
import 'package:image_size_getter/file_input.dart';
import 'package:image_size_getter/image_size_getter.dart';
import 'package:privacyblur/src/utils/temp_cleaner.dart';
import 'package:privacyblur/src/widgets/theme/theme_provider.dart';
import 'package:share_plus/share_plus.dart';

enum ExportResult { success, cancelled, failed }

class ImgTools {
  static const _jpegMimeType = 'image/jpeg';

  int srcWidth = 0;
  int srcHeight = 0;
  bool scaled = false;
  final String saveFileName =
      'blur' + DateTime.now().millisecondsSinceEpoch.toString(); //no extention!
  int _saveCount = 0;

  Future<img_tools.Image> scaleFile(String filePath, int maxSize) async {
    File file;
    if (AppTheme.isDesktop) {
      file = File(filePath);
    } else {
      file = await _fixRotationBug(filePath);
    }

    scaled = false;
    if (maxSize <= 0) return _readFile(file);
    maxSize = (maxSize ~/ 16) * 16;
    Size size;
    size = ImageSizeGetter.getSize(FileInput(file));
    srcWidth = size.width;
    srcHeight = size.height;
    if (srcWidth < 0 || srcHeight < 0) {
      throw const FormatException('Wrong image format');
    }

    var scaleRatio = max(srcWidth, srcHeight) / maxSize;
    if (scaleRatio > 1.0) {
      scaled = true;
      var codec = await img_tools.instantiateImageCodec(file.readAsBytesSync(),
          allowUpscaling: false,
          targetWidth: srcWidth ~/ scaleRatio,
          targetHeight: srcHeight ~/ scaleRatio);
      var frame = await codec.getNextFrame();
      return Future.value(frame.image);
    } else {
      return _readFile(file);
    }
  }

  /// The result is encoded from raw pixels, so no EXIF data (location, camera,
  /// date) of the original photo ends up in it.
  Uint8List encodeJpeg(int width, int height, Uint32List raw) =>
      img_external.encodeJpg(img_external.Image.fromBytes(
          width: width, height: height, bytes: raw.buffer, numChannels: 4));

  /// Writes the image to the photo library (mobile only).
  Future<ExportResult> save2Gallery(Uint8List jpeg, bool needOverride) async {
    try {
      await Gal.putImageBytes(jpeg, name: _createFileName(needOverride));
      _saveCount++;
      return ExportResult.success;
    } catch (err) {
      return _failed(err);
    }
  }

  /// Lets the user pick folder and file name in the system save dialog.
  Future<ExportResult> save2File(Uint8List jpeg) async {
    try {
      final Uri? saved = await FilePicker.saveFile(
          fileName: _exportFileName(), bytes: jpeg, mimeType: _jpegMimeType);
      return saved == null ? ExportResult.cancelled : ExportResult.success;
    } catch (err) {
      return _failed(err);
    }
  }

  /// Writes the file handed over to other apps by [shareFile]. It has to
  /// outlive the share sheet, because the receiving app may read it later;
  /// see [TempCleaner] for when it is removed.
  Future<File> createShareFile(Uint8List jpeg) async {
    final Directory directory = await TempCleaner.emptyShareDirectory();
    final File file = File('${directory.path}/${_exportFileName()}');
    return file.writeAsBytes(jpeg, flush: true);
  }

  /// Opens the system share sheet. [origin] is where it is anchored on iPad
  /// and macOS.
  Future<ExportResult> shareFile(File file, Rect? origin) async {
    try {
      final ShareResult result = await SharePlus.instance.share(ShareParams(
          files: [XFile(file.path, mimeType: _jpegMimeType)],
          sharePositionOrigin: origin));
      return result.status == ShareResultStatus.dismissed
          ? ExportResult.cancelled
          : ExportResult.success;
    } catch (err) {
      return _failed(err);
    }
  }

  ExportResult _failed(Object err) {
    if (kDebugMode) {
      print(err.toString());
    }
    return ExportResult.failed;
  }

  String _exportFileName() =>
      'blur${DateTime.now().millisecondsSinceEpoch}.jpg';

  String _createFileName(bool needOverride) {
    String fileName = saveFileName;
    if (!needOverride) {
      fileName = 'blur' +
          _saveCount.toString() +
          DateTime.now().millisecondsSinceEpoch.toString();
    }
    return fileName;
  }

  Future<img_tools.Image> _readFile(File file) async {
    var completer = Completer<img_tools.Image>();
    img_tools.decodeImageFromList(file.readAsBytesSync(), (result) {
      completer.complete(result);
    });
    var tempImage = await completer.future;
    srcWidth = tempImage.width;
    srcHeight = tempImage.height;
    scaled = false;
    return Future.value(tempImage);
  }

  Future<File> _fixRotationBug(String filename) async {
    File? file;
    bool error = false;
    try {
      file = await FlutterExifRotation.rotateImage(path: filename)
          .timeout(const Duration(seconds: 2));
    } catch (err) {
      error = true;
    }
    if (error) {
      file = await FlutterExifRotation.rotateImage(path: filename)
          .timeout(const Duration(seconds: 10));
    }
    if (file == null) {
      throw const FormatException('Image rotation fix plugin problems');
    } else {
      return Future.value(file);
    }
  }
}
