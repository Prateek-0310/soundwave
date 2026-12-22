import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/music.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({http.Client? client}) : _client = client ?? http.Client();

  static const _configuredBaseUrl = String.fromEnvironment('API_BASE_URL');

  final http.Client _client;
  String? token;

  String get baseUrl {
    if (_configuredBaseUrl.isNotEmpty) {
      return _configuredBaseUrl.replaceFirst(RegExp(r'/+$'), '');
    }
    if (kIsWeb) return 'http://localhost:3000';
    return defaultTargetPlatform == TargetPlatform.android
        ? 'http://10.0.2.2:3000'
        : 'http://localhost:3000';
  }

  Future<AuthSession> login(String identifier, String password) async {
    final result = await _post('/api/auth/login', {
      'username': identifier,
      'email': identifier,
      'password': password,
    });
    return _sessionFrom(result, identifier);
  }

  Future<AuthSession> register({
    required String username,
    required String email,
    required String password,
  }) async {
    final result = await _post('/api/auth/register', {
      'username': username,
      'email': email,
      'password': password,
    });
    return _sessionFrom(result, username);
  }

  AuthSession _sessionFrom(Map<String, dynamic> result, String fallbackName) {
    final user = result['user'];
    final username = user is Map ? user['username']?.toString() : null;
    final accessToken = result['token']?.toString();
    if (accessToken == null || accessToken.isEmpty) {
      throw const ApiException('The server did not return an access token.');
    }
    return AuthSession(
      token: accessToken,
      username: username?.isNotEmpty == true ? username! : fallbackName,
    );
  }

  Future<List<MusicTrack>> fetchTracks() async {
    final result = await _get('/api/music/');
    final values = result['musics'];
    if (values is! List) {
      throw const ApiException('The server returned an invalid music list.');
    }
    return values
        .whereType<Map>()
        .map((value) => MusicTrack.fromJson(Map<String, dynamic>.from(value)))
        .toList();
  }

  Future<List<MusicAlbum>> fetchAlbums() async {
    final result = await _get('/api/music/albums');
    final values = result['albums'];
    if (values is! List) {
      throw const ApiException('The server returned an invalid album list.');
    }
    return values
        .whereType<Map>()
        .map((value) => MusicAlbum.fromJson(Map<String, dynamic>.from(value)))
        .toList();
  }

  Future<Map<String, dynamic>> _get(String path) async {
    return _send(http.Request('GET', Uri.parse('$baseUrl$path')));
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final request = http.Request('POST', Uri.parse('$baseUrl$path'))
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode(body);
    return _send(request);
  }

  Future<Map<String, dynamic>> _send(http.Request request) async {
    request.headers['Accept'] = 'application/json';
    if (token case final accessToken?) {
      request.headers['Authorization'] = 'Bearer $accessToken';
    }

    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 15));
      final response = await http.Response.fromStream(streamed);
      final decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body);

      if (decoded is! Map) {
        throw const ApiException('The server returned an invalid response.');
      }
      final result = Map<String, dynamic>.from(decoded);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(
          result['message']?.toString() ?? 'Request failed.',
          statusCode: response.statusCode,
        );
      }
      return result;
    } on ApiException {
      rethrow;
    } on http.ClientException {
      throw const ApiException(
        'Could not reach the server. Check your connection and API URL.',
      );
    } on FormatException {
      throw const ApiException('The server returned an invalid response.');
    } on Exception {
      throw const ApiException(
        'The request timed out. Check that the backend is running.',
      );
    }
  }

  void dispose() => _client.close();
}
