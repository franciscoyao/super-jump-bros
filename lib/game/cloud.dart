import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import 'leaderboard.dart';
import 'profile.dart';

/// Alphabet used for sync codes. Ambiguous characters (0/O, 1/I) are left out
/// so a code is easy to read out loud and type on another device.
const String _kCodeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/// Length of a sync code (without the display dash).
const int _kCodeLength = 8;

/// A fresh, shareable sync code such as `K7QM3FTA`.
String newSyncCode() {
  final random = math.Random.secure();
  final buffer = StringBuffer();
  for (var i = 0; i < _kCodeLength; i++) {
    buffer.write(_kCodeAlphabet[random.nextInt(_kCodeAlphabet.length)]);
  }
  return buffer.toString();
}

/// Cleans a user-typed code into the stored form (upper-case, no dashes or
/// spaces), so `k7qm-3fta` and `K7QM3FTA` both work.
String normaliseSyncCode(String value) =>
    value.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

/// Renders a code for display, grouped as `K7QM-3FTA`.
String formatSyncCode(String code) {
  final clean = normaliseSyncCode(code);
  if (clean.length != 8) return clean;
  return '${clean.substring(0, 4)}-${clean.substring(4)}';
}

/// The result of trying to load a player from the cloud.
enum CloudLoadStatus { loaded, notFound, offline }

/// Reads and writes player profiles on Supabase, keyed by their sync code, so
/// coins and store unlocks follow a player to any device.
///
/// Talks to the `players` table over the REST API (no extra SDK), which keeps
/// it working on web, desktop and mobile alike.
class CloudProfiles {
  CloudProfiles({http.Client? client, String? url, String? anonKey})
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

  /// Uploads [profile] to the cloud under [code], creating or overwriting the
  /// saved copy. Returns whether the upload went through.
  Future<bool> push(PlayerProfile profile, String code) async {
    if (!isConfigured) return false;
    final clean = normaliseSyncCode(code);
    if (clean.isEmpty) return false;
    try {
      final response = await _client.post(
        Uri.parse('$_url/rest/v1/players?on_conflict=code'),
        headers: {
          ..._headers,
          // Upsert: overwrite the row when the code already exists.
          'Prefer': 'resolution=merge-duplicates,return=minimal',
        },
        body: jsonEncode({
          'code': clean,
          'name': profile.name,
          'character': profile.characterId,
          'image': profile.customImageBase64,
          'coins': profile.coins,
          'owned': profile.ownedCharacters,
          'inventory': profile.inventory,
          'armed': profile.armedPowerUps,
          'best': profile.bestScore,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }),
      );
      return response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  /// Downloads the player saved under [code]. [CloudLoadStatus.notFound] when
  /// nobody has that code, [CloudLoadStatus.offline] when the cloud cannot be
  /// reached.
  Future<(CloudLoadStatus, PlayerProfile?)> pull(String code) async {
    if (!isConfigured) return (CloudLoadStatus.offline, null);
    final clean = normaliseSyncCode(code);
    if (clean.isEmpty) return (CloudLoadStatus.notFound, null);
    final http.Response response;
    try {
      response = await _client.get(
        Uri.parse(
          '$_url/rest/v1/players?code=eq.$clean&select=*&limit=1',
        ),
        headers: _headers,
      );
    } catch (_) {
      return (CloudLoadStatus.offline, null);
    }
    if (response.statusCode != 200) {
      return (CloudLoadStatus.offline, null);
    }
    final rows = jsonDecode(response.body) as List;
    if (rows.isEmpty) return (CloudLoadStatus.notFound, null);
    return (CloudLoadStatus.loaded, _profileFromRow(rows.first, clean));
  }

  PlayerProfile _profileFromRow(Object? row, String code) {
    final map = (row as Map).cast<String, dynamic>();
    return PlayerProfile.fromJson({
      'id': newProfileId(),
      'name': map['name'],
      'character': map['character'],
      'image': map['image'],
      'coins': map['coins'],
      'owned': map['owned'],
      'inventory': map['inventory'],
      'armed': map['armed'],
      'best': map['best'],
      'sync': code,
    });
  }
}
