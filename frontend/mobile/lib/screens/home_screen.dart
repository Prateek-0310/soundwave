import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/music.dart';
import '../services/api_client.dart';
import '../theme.dart';
import 'auth_screen.dart';

const _muted = Color(0xFF96949C);
const _panel = Color(0xFF151518);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _api = ApiClient();
  final _player = AudioPlayer();
  final _searchController = TextEditingController();
  late final StreamSubscription<ProcessingState> _completionSubscription;

  bool _ready = false;
  bool _loadingCatalog = false;
  bool _shuffle = false;
  String? _username;
  String? _catalogError;
  List<MusicTrack> _tracks = [];
  List<MusicAlbum> _albums = [];
  Set<String> _likedIds = {};
  MusicTrack? _currentTrack;
  int _selectedTab = 0;
  String _libraryFilter = 'All';

  @override
  void initState() {
    super.initState();
    _completionSubscription = _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed) unawaited(_advanceTrack(1));
    });
    unawaited(_bootstrap());
  }

  @override
  void dispose() {
    _completionSubscription.cancel();
    _searchController.dispose();
    _api.dispose();
    unawaited(_player.dispose());
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString('access_token');
    final username = preferences.getString('username');
    final liked = preferences.getStringList('liked_track_ids') ?? [];
    if (!mounted) return;
    setState(() {
      _username = token == null ? null : username;
      _likedIds = liked.toSet();
      _ready = true;
    });
    if (token == null) return;
    _api.token = token;
    try {
      await _loadCatalog();
    } on ApiException catch (error) {
      if (error.statusCode == 401) {
        await _clearSession();
      } else if (mounted) {
        setState(() => _catalogError = error.message);
      }
    }
  }

  Future<void> _loadCatalog() async {
    if (mounted) {
      setState(() {
        _loadingCatalog = true;
        _catalogError = null;
      });
    }
    try {
      final tracks = await _api.fetchTracks();
      final albums = await _api.fetchAlbums();
      if (mounted) {
        setState(() {
          _tracks = tracks;
          _albums = albums;
        });
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _catalogError = error.message);
      rethrow;
    } finally {
      if (mounted) setState(() => _loadingCatalog = false);
    }
  }

  Future<void> _authenticate() async {
    final session = await Navigator.of(context).push<AuthSession>(
      MaterialPageRoute(builder: (_) => AuthScreen(api: _api)),
    );
    if (session == null || !mounted) return;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('access_token', session.token);
    await preferences.setString('username', session.username);
    _api.token = session.token;
    setState(() {
      _username = session.username;
      _selectedTab = 0;
    });
    try {
      await _loadCatalog();
    } on ApiException catch (error) {
      if (mounted) _showMessage(error.message);
    }
  }

  Future<void> _clearSession() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove('access_token');
    await preferences.remove('username');
    _api.token = null;
    await _player.stop();
    if (!mounted) return;
    setState(() {
      _username = null;
      _tracks = [];
      _albums = [];
      _currentTrack = null;
      _selectedTab = 0;
    });
  }

  Future<void> _logout() async {
    await _clearSession();
    _showMessage('You have been signed out.');
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _playTrack(MusicTrack track) async {
    if (track.uri.isEmpty) {
      _showMessage('This track does not have an audio file yet.');
      return;
    }
    if (_currentTrack?.id == track.id) {
      if (_player.playing) {
        await _player.pause();
      } else {
        unawaited(_player.play());
      }
      return;
    }
    setState(() => _currentTrack = track);
    try {
      await _player.setUrl(track.uri);
      unawaited(_player.play());
    } catch (_) {
      _showMessage('Could not play this track. Check its audio file.');
    }
  }

  Future<void> _advanceTrack(int direction) async {
    if (_tracks.isEmpty) return;
    var nextIndex = 0;
    if (_currentTrack != null) {
      final currentIndex = _tracks.indexWhere(
        (track) => track.id == _currentTrack!.id,
      );
      if (_shuffle && _tracks.length > 1) {
        nextIndex = Random().nextInt(_tracks.length);
        while (nextIndex == currentIndex) {
          nextIndex = Random().nextInt(_tracks.length);
        }
      } else {
        nextIndex = currentIndex < 0
            ? 0
            : (currentIndex + direction + _tracks.length) % _tracks.length;
      }
    }
    await _playTrack(_tracks[nextIndex]);
  }

  Future<void> _toggleLiked(MusicTrack track) async {
    final updated = Set<String>.from(_likedIds);
    if (!updated.add(track.id)) updated.remove(track.id);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList('liked_track_ids', updated.toList());
    if (mounted) setState(() => _likedIds = updated);
  }

  List<MusicTrack> get _visibleTracks {
    if (_selectedTab == 1) {
      final query = _searchController.text.trim().toLowerCase();
      if (query.isEmpty) return [];
      return _tracks
          .where(
            (track) =>
                track.title.toLowerCase().contains(query) ||
                track.artist.toLowerCase().contains(query),
          )
          .toList();
    }
    if (_selectedTab == 2 && _libraryFilter == 'Liked') {
      return _tracks.where((track) => _likedIds.contains(track.id)).toList();
    }
    return _tracks;
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: lime)),
      );
    }
    if (_username == null) return _welcome();
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _appBar(),
            Expanded(child: _selectedContent()),
            if (_currentTrack != null) _miniPlayer(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: (index) => setState(() {
          _selectedTab = index;
          if (index == 1) _searchController.clear();
        }),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.search_rounded),
            label: 'Search',
          ),
          NavigationDestination(
            icon: Icon(Icons.library_music_outlined),
            selectedIcon: Icon(Icons.library_music_rounded),
            label: 'Library',
          ),
        ],
      ),
    );
  }

  Widget _welcome() {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(15, 12, 15, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(5, 0, 1, 15),
              child: Row(
                children: [
                  const _Brand(),
                  const Spacer(),
                  TextButton(
                    onPressed: _authenticate,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white70,
                      textStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('Log in'),
                  ),
                  const SizedBox(width: 5),
                  FilledButton(
                    onPressed: _authenticate,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFF3F2EF),
                      foregroundColor: const Color(0xFF17171A),
                      minimumSize: const Size(72, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 13),
                    ),
                    child: const Text(
                      'Sign up',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(23),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: Colors.white.withValues(alpha: .055)),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF1A1A1D),
                    Color(0xFF191B17),
                    Color(0xFF211F20),
                  ],
                ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    top: 8,
                    right: -20,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: .38,
                        child: _VinylRecord(
                          size: min(
                            150.0,
                            MediaQuery.sizeOf(context).width * .39,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _Eyebrow('YOUR SPACE. YOUR SOUND.'),
                      const SizedBox(height: 14),
                      Text.rich(
                        const TextSpan(
                          text: 'Find your\nnext ',
                          children: [
                            TextSpan(
                              text: 'favorite.',
                              style: TextStyle(color: lime),
                            ),
                          ],
                        ),
                        style: TextStyle(
                          fontSize: MediaQuery.sizeOf(context).width >= 700
                              ? 61
                              : 39,
                          height: 1.03,
                          fontWeight: FontWeight.w600,
                          letterSpacing: MediaQuery.sizeOf(context).width >= 700
                              ? -3.5
                              : -2.2,
                        ),
                      ),
                      const SizedBox(height: 15),
                      const Text(
                        'The music you love, all in one place. Sign in to explore your collection and press play on something good.',
                        style: TextStyle(
                          color: _muted,
                          fontSize: 12,
                          height: 1.7,
                        ),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: _authenticate,
                        icon: const Icon(Icons.play_arrow_rounded, size: 17),
                        label: const Text('Start listening'),
                        style: FilledButton.styleFrom(
                          backgroundColor: lime,
                          foregroundColor: const Color(0xFF171A11),
                          minimumSize: const Size(0, 42),
                          padding: const EdgeInsets.symmetric(horizontal: 17),
                          textStyle: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Row(
                        children: [
                          Icon(Icons.graphic_eq_rounded, color: lime, size: 17),
                          SizedBox(width: 8),
                          Text(
                            'A better kind of background noise.',
                            style: TextStyle(color: _muted, fontSize: 10),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            const _SectionHeading(
              eyebrow: 'MADE FOR YOU',
              title: 'A little something to start',
            ),
            const SizedBox(height: 13),
            _quickPicks(),
            const SizedBox(height: 24),
            _emptyPanel(
              'There’s room for a favorite.',
              'Log in and your songs and albums will show up here. Your next repeat-worthy track is waiting.',
            ),
          ],
        ),
      ),
      bottomNavigationBar: _guestPlayer(),
    );
  }

  Widget _guestPlayer() {
    return Container(
      height: 76,
      padding: const EdgeInsets.symmetric(horizontal: 13),
      decoration: const BoxDecoration(
        color: Color(0xFF101012),
        border: Border(top: BorderSide(color: Color(0x1AFFFFFF))),
      ),
      child: Row(
        children: [
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(5),
              gradient: const LinearGradient(
                colors: [Color(0xFF383A32), Color(0xFF1B1C1A)],
              ),
            ),
            child: const Icon(Icons.music_note_rounded, color: lime),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pick something you love',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 4),
                Text(
                  'Your next favorite could be here',
                  style: TextStyle(color: _muted, fontSize: 9),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Start listening',
            onPressed: _authenticate,
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFFF3F2EF),
              foregroundColor: const Color(0xFF111113),
            ),
            icon: const Icon(Icons.play_arrow_rounded),
          ),
        ],
      ),
    );
  }

  Widget _appBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(19, 12, 12, 12),
      child: Row(
        children: [
          const _Brand(),
          const Spacer(),
          if (_selectedTab == 0)
            IconButton(
              tooltip: 'Search',
              onPressed: () => setState(() => _selectedTab = 1),
              icon: const Icon(Icons.search_rounded),
            ),
          PopupMenuButton<String>(
            tooltip: 'Account',
            icon: CircleAvatar(
              radius: 17,
              backgroundColor: const Color(0xFF272A21),
              child: Text(
                _username == null || _username!.isEmpty
                    ? 'S'
                    : _username![0].toUpperCase(),
                style: const TextStyle(
                  color: lime,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            onSelected: (value) {
              if (value == 'logout') unawaited(_logout());
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'logout',
                child: Text('Sign out of ${_username ?? 'Soundwave'}'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _selectedContent() {
    switch (_selectedTab) {
      case 1:
        return _searchPage();
      case 2:
        return _libraryPage();
      default:
        return _homePage();
    }
  }

  Widget _homePage() {
    return RefreshIndicator(
      onRefresh: _loadCatalog,
      color: lime,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
            sliver: SliverToBoxAdapter(child: _heroCard()),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(19, 27, 19, 12),
              child: _SectionHeading(
                eyebrow: 'MADE FOR YOU',
                title: 'Your soundtrack, in a few good places',
              ),
            ),
          ),
          SliverToBoxAdapter(child: _quickPicks()),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(19, 28, 19, 10),
              child: _SectionHeading(
                eyebrow: 'THE GOOD STUFF',
                title: 'Your music, all here',
                trailing: _tracks.isEmpty
                    ? null
                    : Text(
                        '${_tracks.length} songs',
                        style: const TextStyle(color: _muted, fontSize: 11),
                      ),
              ),
            ),
          ),
          if (_catalogError != null)
            SliverToBoxAdapter(child: _errorPanel(_catalogError!))
          else if (_tracks.isEmpty)
            SliverToBoxAdapter(
              child: _emptyPanel(
                _loadingCatalog ? 'Loading your music…' : 'No songs yet',
                _loadingCatalog
                    ? 'Your library is on its way.'
                    : 'Tracks added to your account will show up here.',
              ),
            )
          else
            SliverList.builder(
              itemCount: min(_tracks.length, 12),
              itemBuilder: (context, index) =>
                  _trackTile(_tracks[index], index),
            ),
          if (_albums.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(19, 24, 19, 10),
                child: _SectionHeading(
                  eyebrow: 'YOUR COLLECTION',
                  title: 'Albums for the mood',
                ),
              ),
            ),
            SliverToBoxAdapter(child: _albumStrip()),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  Widget _heroCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(21, 21, 88, 21),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: .055)),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF252920), Color(0xFF171719), Color(0xFF1E1C1E)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: 22,
            right: -70,
            child: IgnorePointer(
              child: Opacity(
                opacity: .32,
                child: _VinylRecord(
                  size: min(175.0, MediaQuery.sizeOf(context).width * .43),
                ),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Eyebrow('YOUR SPACE. YOUR SOUND.'),
              const SizedBox(height: 14),
              Text.rich(
                TextSpan(
                  text: 'Find your next\n',
                  children: [
                    TextSpan(
                      text: 'favorite, ${_username ?? 'friend'}.',
                      style: const TextStyle(color: lime),
                    ),
                  ],
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 27,
                  height: 1.12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.8,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Pick a song, settle in, and let the rest of the day wait.',
                style: TextStyle(color: _muted, fontSize: 12, height: 1.6),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  const Icon(Icons.graphic_eq_rounded, color: lime, size: 19),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'A better kind of background noise.',
                      style: TextStyle(color: _muted, fontSize: 10),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_tracks.isNotEmpty)
                    IconButton.filled(
                      onPressed: () => _playTrack(_tracks.first),
                      style: IconButton.styleFrom(
                        backgroundColor: lime,
                        foregroundColor: const Color(0xFF161811),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _quickPicks() {
    const picks = [
      ('Daily soundtrack', Icons.wb_sunny_outlined),
      ('The good stuff', Icons.favorite_border_rounded),
      ('A softer sound', Icons.nights_stay_outlined),
      ('On repeat', Icons.repeat_rounded),
    ];
    return SizedBox(
      height: 72,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 15),
        scrollDirection: Axis.horizontal,
        itemCount: picks.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final pick = picks[index];
          return InkWell(
            borderRadius: BorderRadius.circular(5),
            onTap: () {
              if (_tracks.isEmpty) {
                _authenticate();
              } else {
                _playTrack(_tracks[index % _tracks.length]);
              }
            },
            child: Container(
              width: 205,
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(5),
                color: const Color(0xFF1B1B1F),
              ),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      gradient: LinearGradient(colors: _coverColors(index)),
                    ),
                    child: Icon(pick.$2, color: Colors.white, size: 25),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pick.$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          'A little something good',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: _muted, fontSize: 9),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _searchPage() {
    final query = _searchController.text.trim();
    final lowerQuery = query.toLowerCase();
    final matchingAlbums = _albums.where((album) {
      return album.title.toLowerCase().contains(lowerQuery) ||
          album.artist.toLowerCase().contains(lowerQuery);
    }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
          child: TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            autofocus: true,
            decoration: InputDecoration(
              hintText: 'Songs, artists, albums',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: _panel,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(5),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        Expanded(
          child: query.isEmpty
              ? const Center(
                  child: Text(
                    'Search your music to find the right sound.',
                    style: TextStyle(color: _muted),
                  ),
                )
              : ListView(
                  children: [
                    if (matchingAlbums.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 19),
                        child: _SectionHeading(
                          eyebrow: 'ALBUMS',
                          title: 'Albums',
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 158,
                        child: _albumStrip(albums: matchingAlbums),
                      ),
                    ],
                    const Padding(
                      padding: EdgeInsets.fromLTRB(19, 15, 19, 9),
                      child: _SectionHeading(eyebrow: 'SONGS', title: 'Songs'),
                    ),
                    ..._visibleTracks.asMap().entries.map(
                      (entry) => _trackTile(entry.value, entry.key),
                    ),
                    if (_visibleTracks.isEmpty && matchingAlbums.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: Text(
                            'No matches. Try another title or artist.',
                            style: TextStyle(color: _muted),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _libraryPage() {
    final visible = _libraryFilter == 'Albums'
        ? <MusicTrack>[]
        : _visibleTracks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
          child: Row(
            children: [
              const Expanded(
                child: _SectionHeading(
                  eyebrow: 'YOUR COLLECTION',
                  title: 'Your library',
                ),
              ),
              IconButton(
                tooltip: 'Refresh library',
                onPressed: () => _loadCatalog(),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 19),
          child: Wrap(
            spacing: 8,
            children: ['All', 'Songs', 'Albums', 'Liked'].map((filter) {
              final selected = _libraryFilter == filter;
              return ChoiceChip(
                label: Text(filter),
                selected: selected,
                onSelected: (_) => setState(() => _libraryFilter = filter),
                selectedColor: lime,
                labelStyle: TextStyle(
                  color: selected ? const Color(0xFF171A11) : Colors.white,
                  fontSize: 11,
                ),
                backgroundColor: _panel,
                side: BorderSide.none,
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _libraryFilter == 'Albums'
              ? _albums.isEmpty
                    ? _emptyPanel('No albums yet', 'Albums will appear here.')
                    : ListView(children: [_albumGrid()])
              : visible.isEmpty
              ? _emptyPanel(
                  _libraryFilter == 'Liked'
                      ? 'No liked songs yet'
                      : 'Your library is waiting',
                  _libraryFilter == 'Liked'
                      ? 'Tap the heart on any song to save it here.'
                      : 'Songs added to your account will show up here.',
                )
              : ListView.builder(
                  itemCount: visible.length,
                  itemBuilder: (context, index) =>
                      _trackTile(visible[index], index),
                ),
        ),
      ],
    );
  }

  Widget _albumStrip({List<MusicAlbum>? albums}) {
    final values = albums ?? _albums;
    return SizedBox(
      height: 158,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 19),
        scrollDirection: Axis.horizontal,
        itemCount: values.length,
        separatorBuilder: (context, index) => const SizedBox(width: 11),
        itemBuilder: (context, index) =>
            SizedBox(width: 132, child: _albumCard(values[index], index)),
      ),
    );
  }

  Widget _albumGrid() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(19, 4, 19, 19),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: _albums.asMap().entries.map((entry) {
          return SizedBox(
            width: 145,
            child: _albumCard(entry.value, entry.key),
          );
        }).toList(),
      ),
    );
  }

  Widget _albumCard(MusicAlbum album, int index) {
    return InkWell(
      borderRadius: BorderRadius.circular(5),
      onTap: () => _showAlbum(album),
      child: Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 91,
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: _coverColors(index),
                ),
              ),
              child: const Icon(
                Icons.album_rounded,
                color: Colors.white70,
                size: 37,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              album.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 3),
            Text(
              album.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _muted, fontSize: 9),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAlbum(MusicAlbum album) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF17171A),
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _SectionHeading(
                      eyebrow: 'ALBUM · ${album.artist.toUpperCase()}',
                      title: album.title,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Play album',
                    onPressed: album.tracks.isEmpty
                        ? null
                        : () {
                            Navigator.pop(context);
                            _playTrack(album.tracks.first);
                          },
                    icon: const Icon(Icons.play_circle_fill_rounded),
                    color: lime,
                    iconSize: 34,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (album.tracks.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 15),
                  child: Text(
                    'This album does not have any tracks yet.',
                    style: TextStyle(color: _muted),
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: album.tracks.length,
                    itemBuilder: (context, index) =>
                        _trackTile(album.tracks[index], index, inset: false),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _trackTile(MusicTrack track, int index, {bool inset = true}) {
    final isCurrent = _currentTrack?.id == track.id;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: inset ? 19 : 0, vertical: 2),
      child: Material(
        color: isCurrent ? const Color(0xFF1C2117) : Colors.transparent,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: () => _playTrack(track),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: Row(
              children: [
                _Artwork(seed: track.id),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isCurrent ? lime : Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _muted, fontSize: 10),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: _likedIds.contains(track.id)
                      ? 'Remove from liked songs'
                      : 'Add to liked songs',
                  onPressed: () => _toggleLiked(track),
                  icon: Icon(
                    _likedIds.contains(track.id)
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    size: 19,
                    color: _likedIds.contains(track.id) ? lime : _muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniPlayer() {
    final track = _currentTrack!;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 4, 10, 8),
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 2),
      decoration: BoxDecoration(
        color: const Color(0xFF202023),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _Artwork(seed: track.id, size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted, fontSize: 9),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: _shuffle ? 'Turn shuffle off' : 'Turn shuffle on',
                onPressed: () => setState(() => _shuffle = !_shuffle),
                color: _shuffle ? lime : _muted,
                icon: const Icon(Icons.shuffle_rounded),
              ),
              IconButton(
                tooltip: 'Previous track',
                onPressed: () => _advanceTrack(-1),
                icon: const Icon(Icons.skip_previous_rounded),
              ),
              StreamBuilder<PlayerState>(
                stream: _player.playerStateStream,
                builder: (context, snapshot) {
                  final playing = snapshot.data?.playing ?? false;
                  return IconButton.filled(
                    tooltip: playing ? 'Pause' : 'Play',
                    onPressed: () {
                      if (playing) {
                        _player.pause();
                      } else {
                        unawaited(_player.play());
                      }
                    },
                    style: IconButton.styleFrom(
                      backgroundColor: lime,
                      foregroundColor: const Color(0xFF171A11),
                    ),
                    icon: Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    ),
                  );
                },
              ),
              IconButton(
                tooltip: 'Next track',
                onPressed: () => _advanceTrack(1),
                icon: const Icon(Icons.skip_next_rounded),
              ),
            ],
          ),
          StreamBuilder<Duration?>(
            stream: _player.durationStream,
            builder: (context, durationSnapshot) {
              final duration = durationSnapshot.data ?? Duration.zero;
              return StreamBuilder<Duration>(
                stream: _player.positionStream,
                builder: (context, positionSnapshot) {
                  final position = positionSnapshot.data ?? Duration.zero;
                  final maximum = max(1, duration.inMilliseconds).toDouble();
                  return SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 2,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 4,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 10,
                      ),
                    ),
                    child: Slider(
                      value: position.inMilliseconds
                          .clamp(0, maximum.toInt())
                          .toDouble(),
                      min: 0,
                      max: maximum,
                      onChanged: duration == Duration.zero
                          ? null
                          : (value) => _player.seek(
                              Duration(milliseconds: value.round()),
                            ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _errorPanel(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 8),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            const Icon(Icons.wifi_off_rounded, color: _muted),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: _muted, fontSize: 11),
              ),
            ),
            IconButton(
              tooltip: 'Retry',
              onPressed: () => _loadCatalog(),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyPanel(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(19, 5, 19, 12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: .06)),
        ),
        child: Column(
          children: [
            const Icon(Icons.graphic_eq_rounded, color: lime, size: 25),
            const SizedBox(height: 9),
            Text(
              title,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 5),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted, fontSize: 11, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.graphic_eq_rounded, color: lime, size: 24),
        const SizedBox(width: 7),
        Text.rich(
          TextSpan(
            text: 'sound',
            children: [
              TextSpan(
                text: 'wave',
                style: TextStyle(color: Colors.white.withValues(alpha: .57)),
              ),
            ],
          ),
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            letterSpacing: -.8,
          ),
        ),
      ],
    );
  }
}

class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: const BoxDecoration(color: lime, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(
          text,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 9,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.35,
          ),
        ),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.eyebrow,
    required this.title,
    this.trailing,
  });

  final String eyebrow;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                eyebrow,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.25,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.4,
                ),
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class _VinylRecord extends StatelessWidget {
  const _VinylRecord({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const RadialGradient(
            colors: [Color(0xFF282827), Color(0xFF151516), Color(0xFF222221)],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: .12)),
          boxShadow: [
            BoxShadow(
              color: lime.withValues(alpha: .09),
              blurRadius: 40,
              spreadRadius: 8,
            ),
            const BoxShadow(color: Colors.black38, blurRadius: 25),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.all(size * .11),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: .09)),
              boxShadow: [
                BoxShadow(
                  color: Colors.white.withValues(alpha: .025),
                  spreadRadius: -size * .08,
                  blurRadius: size * .1,
                ),
              ],
            ),
            child: Center(
              child: Container(
                width: size * .25,
                height: size * .25,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [Color(0xFFD7F49A), Color(0xFF748B4D)],
                  ),
                ),
                child: Icon(
                  Icons.graphic_eq_rounded,
                  color: const Color(0xFF24291A),
                  size: size * .13,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork({required this.seed, this.size = 45});

  final String seed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = _coverColors(seed.hashCode & 0x7fffffff);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(11),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Icon(
        Icons.graphic_eq_rounded,
        size: size * .48,
        color: Colors.white.withValues(alpha: .88),
      ),
    );
  }
}

List<Color> _coverColors(int seed) {
  const palettes = [
    [Color(0xFF9C795E), Color(0xFF4B3A36)],
    [Color(0xFFC4798B), Color(0xFF58394F)],
    [Color(0xFF7196A0), Color(0xFF334A58)],
    [Color(0xFF9EAD61), Color(0xFF48553A)],
    [Color(0xFF8F7AAF), Color(0xFF4C3A67)],
  ];
  return palettes[seed % palettes.length];
}
