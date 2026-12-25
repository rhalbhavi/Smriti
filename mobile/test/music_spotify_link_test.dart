import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smriti/core/models/music_library.dart';
import 'package:smriti/core/services/music_repository.dart';
import 'package:smriti/features/music/music_screen.dart';

class _MemoryMusicRepository extends MusicRepository {
  MusicLibrarySnapshot value = const MusicLibrarySnapshot();

  @override
  Future<MusicLibrarySnapshot> load() async => value;

  @override
  Future<void> save(MusicLibrarySnapshot snapshot) async {
    value = snapshot;
  }
}

void main() {
  testWidgets('Music hides the optional Spotify link card', (tester) async {
    final repository = _MemoryMusicRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MusicScreen(repository: repository)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Link Spotify'), findsNothing);
    expect(find.text('Optional Spotify link'), findsNothing);
    expect(find.text('Spotify linked'), findsNothing);
  });
}
