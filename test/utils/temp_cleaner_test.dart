import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:privacyblur/src/utils/temp_cleaner.dart';

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('temp_cleaner_test');
    File('${tmp.path}/original.jpg').createSync();
    for (final dir in ['privacyblur_share', 'share_plus', 'file_picker']) {
      File('${tmp.path}/$dir/a.jpg').createSync(recursive: true);
    }
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  Set<String> names() =>
      tmp.listSync().map((e) => e.path.split('/').last).toSet();

  test('closing the editor only keeps the shared copies', () async {
    await TempCleaner.clearDirectory(tmp, keepShared: true);
    expect(names(), {'privacyblur_share', 'share_plus'});
  });

  test('starting the app removes everything', () async {
    await TempCleaner.clearDirectory(tmp, keepShared: false);
    expect(names(), isEmpty);
  });
}
