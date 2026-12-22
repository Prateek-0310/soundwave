import 'package:flutter_test/flutter_test.dart';
import 'package:soundwave_app/models/music.dart';

void main() {
  group('MusicTrack', () {
    test('parses populated artist data from the API', () {
      final track = MusicTrack.fromJson({
        '_id': 'track-1',
        'title': 'Midnight Drive',
        'uri': 'https://cdn.example.com/track.mp3',
        'artist': {'username': 'Nova'},
      });

      expect(track.id, 'track-1');
      expect(track.title, 'Midnight Drive');
      expect(track.artist, 'Nova');
      expect(track.uri, 'https://cdn.example.com/track.mp3');
    });

    test('provides readable defaults for incomplete records', () {
      final track = MusicTrack.fromJson({'id': 'track-2'});

      expect(track.title, 'Untitled track');
      expect(track.artist, 'Unknown artist');
      expect(track.uri, isEmpty);
    });
  });

  test('parses populated album tracks', () {
    final album = MusicAlbum.fromJson({
      '_id': 'album-1',
      'title': 'After Hours',
      'artist': {'username': 'Nova'},
      'musics': [
        {
          '_id': 'track-1',
          'title': 'Midnight Drive',
          'uri': 'https://cdn.example.com/track.mp3',
          'artist': {'username': 'Nova'},
        },
      ],
    });

    expect(album.artist, 'Nova');
    expect(album.tracks, hasLength(1));
    expect(album.tracks.single.title, 'Midnight Drive');
  });
}
