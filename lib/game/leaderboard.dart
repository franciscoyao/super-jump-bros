import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:realtime_client/realtime_client.dart';

/// Supabase project credentials for the shared online leaderboard.
///
/// Pass them at build time:
///
/// ```
/// flutter run -d macos \
///   --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
///   --dart-define=SUPABASE_ANON_KEY=eyJhbGci...
/// ```
///
/// or paste them into the defaults below.
const String kSupabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://hbzobdnztrmnrdvpgjue.supabase.co',
);
const String kSupabaseAnonKey = String.fromEnvironment(
  'SUPABASE_ANON_KEY',
  defaultValue:
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imhiem9iZG56dHJtbnJkdnBnanVlIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTc0Mjk5MjEsImV4cCI6MjExMzAwNTkyMX0.ITinuDGRFGrzY9zbuYupe-sQs4v_kD7JGj4Zs_o0z9Q',
);

/// One record on the online leaderboard.
class ScoreEntry {
  const ScoreEntry({required this.name, required this.score, this.coins = 0});

  final String name;
  final int score;
  final int coins;

  factory ScoreEntry.fromJson(Map<String, dynamic> json) => ScoreEntry(
    name: (json['name'] as String?) ?? 'Player',
    score: (json['score'] as num?)?.toInt() ?? 0,
    coins: (json['coins'] as num?)?.toInt() ?? 0,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'score': score,
    'coins': coins,
  };
}

/// Talks to the shared Supabase `scores` table over its REST API, so the game
/// needs no extra SDK and works on web, desktop and mobile alike.
class Leaderboard {
  Leaderboard({http.Client? client, String? url, String? anonKey})
    : _client = client ?? http.Client(),
      _url = _withoutTrailingSlash(url ?? kSupabaseUrl),
      _anonKey = (anonKey ?? kSupabaseAnonKey).trim();

  final http.Client _client;
  final String _url;
  final String _anonKey;

  static String _withoutTrailingSlash(String value) {
    final trimmed = value.trim();
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  /// True once the project URL and anon key are set.
  bool get isConfigured => _url.isNotEmpty && _anonKey.isNotEmpty;

  Map<String, String> get _headers => {
    'apikey': _anonKey,
    'Authorization': 'Bearer $_anonKey',
    'Content-Type': 'application/json',
  };

  /// Best record per player name, highest score first.
  Future<List<ScoreEntry>> fetchTop({int limit = 20}) async {
    if (!isConfigured) return const [];
    final uri = Uri.parse(
      '$_url/rest/v1/scores'
      '?select=name,score,coins&order=score.desc&limit=$limit',
    );
    final http.Response response;
    try {
      response = await _client.get(uri, headers: _headers);
    } catch (_) {
      throw LeaderboardException(
        'Could not reach the online board. Check your connection.',
      );
    }
    if (response.statusCode != 200) {
      throw LeaderboardException(
        'Could not load records (HTTP ${response.statusCode}).',
      );
    }
    final rows = (jsonDecode(response.body) as List)
        .cast<Map<String, dynamic>>()
        .map(ScoreEntry.fromJson);
    return _bestPerName(rows);
  }

  /// Publishes [entry] and returns the refreshed board, or `null` when the
  /// score could not be sent (no network / offline).
  Future<List<ScoreEntry>?> submit(ScoreEntry entry, {int limit = 20}) async {
    if (!isConfigured) return null;
    try {
      final response = await _client.post(
        Uri.parse('$_url/rest/v1/scores'),
        headers: {..._headers, 'Prefer': 'return=minimal'},
        body: jsonEncode(entry.toJson()),
      );
      if (response.statusCode >= 300) {
        throw LeaderboardException(
          'Could not save the score (HTTP ${response.statusCode}).',
        );
      }
      return await fetchTop(limit: limit);
    } on LeaderboardException {
      rethrow;
    } catch (_) {
      return null;
    }
  }

  /// Rank of [entry] inside [board] (1 = best), or `null` when it is not there.
  static int? rankOf(ScoreEntry entry, List<ScoreEntry> board) {
    final index = board.indexWhere(
      (row) => row.name == entry.name && row.score == entry.score,
    );
    return index < 0 ? null : index + 1;
  }

  /// Keeps only each player's best score.
  static List<ScoreEntry> _bestPerName(Iterable<ScoreEntry> rows) {
    final best = <String, ScoreEntry>{};
    for (final row in rows) {
      final current = best[row.name];
      if (current == null || row.score > current.score) best[row.name] = row;
    }
    return best.values.toList()..sort((a, b) => b.score.compareTo(a.score));
  }

  RealtimeClient? _realtime;
  StreamController<void>? _changes;

  /// True once the live connection has been opened.
  bool get isLive => _realtime != null;

  /// Emits every time any player adds or changes a record, so the board can be
  /// refreshed while it is on screen. One shared connection is reused.
  Stream<void> watch() {
    final existing = _changes;
    if (existing != null) return existing.stream;

    final controller = StreamController<void>.broadcast();
    _changes = controller;
    if (isConfigured) {
      _realtime = _connect(controller);
    }
    return controller.stream;
  }

  RealtimeClient _connect(StreamController<void> controller) {
    final client = RealtimeClient(_websocketUrl, params: {'apikey': _anonKey});
    client
        .channel('public:scores')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'scores',
          callback: (_) {
            if (!controller.isClosed) controller.add(null);
          },
        )
        .subscribe();
    return client;
  }

  /// `https://xyz.supabase.co` becomes `wss://xyz.supabase.co/realtime/v1`.
  String get _websocketUrl {
    final socketUrl = _url.startsWith('https://')
        ? _url.replaceFirst('https://', 'wss://')
        : _url.replaceFirst('http://', 'ws://');
    return '$socketUrl/realtime/v1';
  }

  /// Drops the live connection. The next [watch] reconnects.
  Future<void> closeRealtime() async {
    final client = _realtime;
    final changes = _changes;
    _realtime = null;
    _changes = null;
    await client?.disconnect();
    await changes?.close();
  }
}

/// Thrown when Supabase answers with an error status.
class LeaderboardException implements Exception {
  LeaderboardException(this.message);

  final String message;

  @override
  String toString() => message;
}
