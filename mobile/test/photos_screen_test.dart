import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/services/photo_library_repository.dart';
import 'package:smriti/core/localization/app_strings.dart';
import 'package:smriti/features/photos/photos_screen.dart';

class _EmptyPhotoRepository extends PhotoLibraryRepository {
  @override
  Future<PhotoLibrarySnapshot> load() async => const PhotoLibrarySnapshot();

  @override
  Future<Uint8List?> readBytes(PhotoAsset asset) async => null;
}

Widget _galleryApp() => MaterialApp(
  supportedLocales: AppStrings.supportedLocales,
  localizationsDelegates: AppStrings.delegates,
  home: Scaffold(body: PhotosScreen(repository: _EmptyPhotoRepository())),
);

void main() {
  testWidgets(
    'Gallery starts with real media sections and explains selection',
    (tester) async {
      await tester.pumpWidget(_galleryApp());
      await tester.pump();
      await tester.pump();

      expect(find.text('Gallery'), findsOneWidget);
      expect(find.text('People'), findsOneWidget);
      expect(find.text('My Albums'), findsOneWidget);
      expect(find.text('Best Moments'), findsOneWidget);
      expect(find.text('Unidentified People'), findsNothing);
      await tester.tap(find.byTooltip('Choose photos and videos'));
      await tester.pump();
      expect(find.text('Bring your memories into Smriti'), findsNWidgets(2));
      expect(find.text('Maybe Later'), findsOneWidget);
      expect(find.text('Choose Photos & Videos'), findsNWidgets(2));
      expect(find.textContaining('upload new Gallery items'), findsOneWidget);
    },
  );

  testWidgets('portrait album cards use three columns', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_galleryApp());
    await tester.pump();
    await tester.pump();
    final grid = tester.widget<GridView>(find.byType(GridView).first);
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 3);
    expect(find.text('Create Album'), findsOneWidget);
  });

  testWidgets('identification interaction is clearly a non-persistent demo', (
    tester,
  ) async {
    await tester.pumpWidget(_galleryApp());
    await tester.pump();
    await tester.pump();

    await tester.tap(find.text('Try identification demo'));
    await tester.pumpAndSettle();
    expect(find.text('Who is this person?'), findsOneWidget);
    expect(find.textContaining('No actual facial recognition'), findsOneWidget);
    expect(
      find.byTooltip('Speech is disabled in this demonstration'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField).last, 'Meera');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('How is Meera related to you?'), findsOneWidget);

    await tester.tap(find.text('Save demo'));
    await tester.pumpAndSettle();
    expect(
      find.text('Demonstration complete. Nothing was saved.'),
      findsOneWidget,
    );
  });
}
