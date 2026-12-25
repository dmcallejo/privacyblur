import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:privacyblur/src/screens/image/widgets/export_actions.dart';
import 'package:privacyblur/src/widgets/action_sheet_builder.dart';
import 'package:privacyblur/src/widgets/theme/icons_provider.dart';

void main() {
  Future<void> pump(WidgetTester tester,
      {bool showSave = true,
      bool enabled = true,
      VoidCallback? onSave,
      void Function(Rect?)? onShare}) {
    return tester.pumpWidget(MaterialApp(
        home: Scaffold(
            appBar: AppBar(actions: [
      ExportActions(
          showSave: showSave,
          showShare: true,
          enabled: enabled,
          onSave: onSave ?? () {},
          onShare: onShare ?? (_) {})
    ]))));
  }

  testWidgets('shows icons and reports the place of the share button',
      (tester) async {
    var saves = 0;
    Rect? origin;
    await pump(tester, onSave: () => saves++, onShare: (r) => origin = r);
    await tester.tap(find.byIcon(AppIcons.save));
    await tester.tap(find.byIcon(AppIcons.share));
    expect(saves, 1);
    expect(origin!.contains(tester.getCenter(find.byIcon(AppIcons.share))),
        isTrue);
  });

  testWidgets('only share is left once the image is saved', (tester) async {
    await pump(tester, showSave: false);
    expect(find.byIcon(AppIcons.save), findsNothing);
    expect(find.byIcon(AppIcons.share), findsOneWidget);
  });

  testWidgets('buttons do nothing while exporting', (tester) async {
    await pump(tester,
        enabled: false,
        onSave: () => fail('save'),
        onShare: (_) => fail('share'));
    await tester.tap(find.byIcon(AppIcons.save));
    await tester.tap(find.byIcon(AppIcons.share));
  });

  testWidgets('action sheet returns the choice, or null when dismissed',
      (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      context = c;
      return const SizedBox();
    })));
    Future<int?> open() => AppActionSheetBuilder.build<int>(context, items: [
          ActionSheetItem(value: 1, icon: AppIcons.gallery, title: 'gallery'),
          ActionSheetItem(value: 2, icon: AppIcons.folder, title: 'file'),
        ], cancelTitle: 'cancel');

    var choice = open();
    await tester.pumpAndSettle();
    await tester.tap(find.text('file'));
    await tester.pumpAndSettle();
    expect(await choice, 2);

    choice = open();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(await choice, isNull);
  });
}
