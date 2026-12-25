import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:privacyblur/resources/localization/keys.dart';
import 'package:privacyblur/src/data/services/face_detection.dart';
import 'package:privacyblur/src/data/services/heap_size.dart';
import 'package:privacyblur/src/data/services/local_storage.dart';
import 'package:privacyblur/src/screens/image/helpers/image_events.dart';
import 'package:privacyblur/src/screens/image/helpers/image_states.dart';
import 'package:privacyblur/src/screens/image/image_bloc.dart';
import 'package:privacyblur/src/screens/image/image_repo.dart';
import 'package:privacyblur/src/screens/image/utils/filter_position.dart';
import 'package:privacyblur/src/screens/image/utils/image_tools.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _size = 700; // big enough for a visible effect strength

/// 1px black and white stripes: blurred or pixelated areas turn grey
Future<ui.Image> _stripes() async {
  final pixels = Uint32List(_size * _size);
  for (int i = 0; i < pixels.length; i++) {
    pixels[i] = (i % _size).isEven ? 0xffffffff : 0xff000000;
  }
  final buffer =
      await ui.ImmutableBuffer.fromUint8List(pixels.buffer.asUint8List());
  final codec = await ui.ImageDescriptor.raw(buffer,
          width: _size, height: _size, pixelFormat: ui.PixelFormat.rgba8888)
      .instantiateCodec();
  return (await codec.getNextFrame()).image;
}

class _HeapSize implements HeapSize {
  @override
  Future<dynamic> getSize() async => -1;
}

class _FakeImgTools extends ImgTools {
  ExportResult result = ExportResult.success;
  bool shareFileFails = false;
  final List<String> calls = [];
  late Uint8List jpeg;

  @override
  Future<ui.Image> scaleFile(String filePath, int maxSize) => _stripes();

  Future<ExportResult> _export(String call, Uint8List bytes) async {
    calls.add(call);
    jpeg = bytes;
    return result;
  }

  @override
  Future<ExportResult> save2Gallery(Uint8List jpeg, bool needOverride) =>
      _export('gallery', jpeg);

  @override
  Future<ExportResult> save2File(Uint8List jpeg) => _export('file', jpeg);

  @override
  Future<File> createShareFile(Uint8List jpeg) async {
    if (shareFileFails) throw const FileSystemException('disk full');
    this.jpeg = jpeg;
    return File('unused.jpg');
  }

  @override
  Future<ExportResult> shareFile(File file, ui.Rect? origin) async {
    calls.add('share');
    return result;
  }

  /// contrast between two neighbour pixels in the exported picture
  num contrastAt(int x, int y) {
    final image = img.decodeJpg(jpeg)!;
    return (image.getPixel(x, y).r - image.getPixel(x + 1, y).r).abs();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeImgTools tools;
  late ImageBloc bloc;
  late List<ImageStateBase?> states;

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 300));

  ImageStateScreen screen() => states.whereType<ImageStateScreen>().last;

  List<String> messages() => states
      .whereType<ImageStateFeedback>()
      .map((s) => s.messageData)
      .toList();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FilterPosition.resetStoredInfo();
    tools = _FakeImgTools();
    bloc = ImageBloc(
        ImageRepository(LocalStorage(), _HeapSize()), tools, FaceDetection());
    states = [];
    bloc.stream.listen(states.add);
    bloc.add(ImageEventSelected('any.jpg'));
    await settle();
  });

  tearDown(() => bloc.close());

  test('nothing to share before the first change', () {
    expect(screen().canShare, isFalse);
  });

  test('an area is exported blurred even right after it was added', () async {
    bloc.add(ImageEventNewFilter(100, 100));
    bloc.add(ImageEventShare(null)); // before the delayed redraw
    await settle();
    expect(tools.contrastAt(100, 100), lessThan(60));
    expect(tools.contrastAt(2, 2), greaterThan(200));
  });

  test('a moved area is exported blurred at its new place', () async {
    bloc.add(ImageEventNewFilter(60, 60));
    await settle();
    bloc.add(ImageEventPositionChanged(140, 140));
    bloc.add(ImageEventSave2Disk(SaveTarget.file));
    await settle();
    expect(tools.contrastAt(140, 140), lessThan(60));
  });

  test('sharing keeps areas editable and the image unsaved', () async {
    bloc.add(ImageEventNewFilter(100, 100));
    await settle();
    bloc.add(ImageEventShare(const ui.Rect.fromLTWH(1, 2, 3, 4)));
    await settle();
    expect(tools.calls, ['share']);
    expect(screen().isImageSaved, isFalse);
    expect(screen().positions, hasLength(1));
    expect(screen().isExporting, isFalse);
    expect(messages(), isEmpty);
  });

  test('sharing also works after saving', () async {
    bloc.add(ImageEventNewFilter(100, 100));
    bloc.add(ImageEventSave2Disk(SaveTarget.file));
    await settle();
    expect(screen().isImageSaved, isTrue);
    expect(screen().canShare, isTrue);
    bloc.add(ImageEventShare(null));
    await settle();
    expect(tools.calls, ['file', 'share']);
    expect(tools.contrastAt(100, 100), lessThan(60));
    expect(screen().isImageSaved, isTrue);
  });

  test('only saving to the gallery offers to replace it later', () async {
    bloc.add(ImageEventNewFilter(100, 100));
    bloc.add(ImageEventSave2Disk(SaveTarget.file));
    await settle();
    expect(screen().savedOnce, isFalse);
    bloc.add(ImageEventNewFilter(50, 50));
    bloc.add(ImageEventSave2Disk(SaveTarget.gallery));
    await settle();
    expect(tools.calls, ['file', 'gallery']);
    expect(screen().savedOnce, isTrue);
    expect(messages(), List.filled(2, Keys.Messages_Infos_Success_Saved));
  });

  for (final result in [ExportResult.cancelled, ExportResult.failed]) {
    test('$result while saving leaves everything as it was', () async {
      tools.result = result;
      bloc.add(ImageEventNewFilter(100, 100));
      bloc.add(ImageEventSave2Disk(SaveTarget.file));
      await settle();
      expect(screen().isImageSaved, isFalse);
      expect(screen().isExporting, isFalse);
      expect(screen().positions, hasLength(1));
      expect(messages(), [
        if (result == ExportResult.failed) Keys.Messages_Errors_File_System
      ]);
    });

    test('$result while sharing', () async {
      tools.result = result;
      bloc.add(ImageEventNewFilter(100, 100));
      bloc.add(ImageEventShare(null));
      await settle();
      expect(messages(),
          [if (result == ExportResult.failed) Keys.Messages_Errors_Share]);
    });
  }

  test('a share file that cannot be written is reported', () async {
    tools.shareFileFails = true;
    bloc.add(ImageEventNewFilter(100, 100));
    bloc.add(ImageEventShare(null));
    await settle();
    expect(tools.calls, isEmpty);
    expect(messages(), [Keys.Messages_Errors_Share]);
    expect(screen().isExporting, isFalse);
  });

  test('a second tap while exporting is ignored', () async {
    bloc.add(ImageEventNewFilter(100, 100));
    bloc.add(ImageEventSave2Disk(SaveTarget.file));
    bloc.add(ImageEventSave2Disk(SaveTarget.file));
    await settle();
    expect(tools.calls, ['file']);
  });
}
