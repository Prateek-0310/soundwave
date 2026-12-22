class MusicTrack {
  const MusicTrack({
    required this.id,
    required this.title,
    required this.uri,
    required this.artist,
  });

  final String id;
  final String title;
  final String uri;
  final String artist;

  factory MusicTrack.fromJson(Map<String, dynamic> json) {
    final artistValue = json['artist'];
    final artist = artistValue is Map
        ? artistValue['username']?.toString()
        : null;

    return MusicTrack(
      id: (json['_id'] ?? json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Untitled track').toString(),
      uri: (json['uri'] ?? '').toString(),
      artist: artist?.isNotEmpty == true ? artist! : 'Unknown artist',
    );
  }
}

class MusicAlbum {
  const MusicAlbum({
    required this.id,
    required this.title,
    required this.artist,
    required this.tracks,
  });

  final String id;
  final String title;
  final String artist;
  final List<MusicTrack> tracks;

  factory MusicAlbum.fromJson(Map<String, dynamic> json) {
    final artistValue = json['artist'];
    final artist = artistValue is Map
        ? artistValue['username']?.toString()
        : null;
    final musicValues = json['musics'];
    final tracks = musicValues is List
        ? musicValues
              .whereType<Map>()
              .map(
                (value) =>
                    MusicTrack.fromJson(Map<String, dynamic>.from(value)),
              )
              .toList()
        : <MusicTrack>[];

    return MusicAlbum(
      id: (json['_id'] ?? json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Untitled album').toString(),
      artist: artist?.isNotEmpty == true ? artist! : 'Unknown artist',
      tracks: tracks,
    );
  }
}

class AuthSession {
  const AuthSession({required this.token, required this.username});

  final String token;
  final String username;
}
