import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';

class PhoneNetwork {
  final String name;
  final int color;
  final List<String> prefixes;

  const PhoneNetwork(this.name, this.color, this.prefixes);
}

enum PhoneNetworkStatus { empty, incomplete, unknown, known }

class PhoneNetworkResult {
  final PhoneNetworkStatus status;
  final PhoneNetwork? network;

  const PhoneNetworkResult(this.status, [this.network]);
}

/// Finds the Tanzania mobile network of a number from its prefix.
/// The list comes from `GET /phone-networks` and is kept on the phone, so
/// detection is instant and works offline. A ported number still shows its
/// original network: use it as a guide only.
class PhoneNetworks extends ChangeNotifier {
  PhoneNetworks._();
  static final PhoneNetworks instance = PhoneNetworks._();

  static const _cacheKey = 'phone_networks_v1';
  static const _code = '255';
  static const _localLength = 9;

  /// Used until the first successful download.
  static const _builtIn = [
    PhoneNetwork('Vodacom', 0xFFD40000, ['072', '074', '075', '076', '079']),
    PhoneNetwork('Airtel', 0xFFB3122B, ['066', '068', '069', '078']),
    PhoneNetwork('Yas', 0xFF1F3C88, ['065', '067', '070', '071', '077']),
    PhoneNetwork('Halotel', 0xFFB8500A, ['061', '062', '063']),
    PhoneNetwork('TTCL', 0xFF00689D, ['073']),
  ];

  List<PhoneNetwork> _networks = _builtIn;

  /// Loads the saved list, then refreshes it from the server in the background.
  Future<void> load(ApiClient client) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_cacheKey);
      if (saved != null) apply(jsonDecode(saved));
      final res = await client.get('/phone-networks', auth: false);
      if (apply(res['data'])) {
        await prefs.setString(_cacheKey, jsonEncode(res['data']));
      }
    } catch (_) {
      // Offline or an older server: keep the list we already have.
    }
  }

  /// Returns false and changes nothing when [data] is not a usable list.
  @visibleForTesting
  bool apply(dynamic data) {
    final rows = data is Map ? data['networks'] : null;
    if (rows is! List) return false;
    final parsed = <PhoneNetwork>[
      for (final row in rows.whereType<Map>())
        if ('${row['name'] ?? ''}'.isNotEmpty && row['prefixes'] is List)
          PhoneNetwork(
            '${row['name']}',
            _parseColor('${row['color'] ?? ''}'),
            [for (final p in row['prefixes'] as List) '$p'],
          ),
    ];
    if (parsed.isEmpty) return false;
    _networks = parsed;
    notifyListeners();
    return true;
  }

  static int _parseColor(String hex) {
    final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
    return value == null ? 0xFF6B6B6B : 0xFF000000 | value;
  }

  /// "+255 754...", "0754..." and "754..." all become "754...".
  static String localDigits(String value) {
    final digits =
        value.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp('^00'), '');
    if (_code.startsWith(digits)) return '';
    return digits
        .replaceFirst(RegExp('^($_code)+'), '')
        .replaceFirst(RegExp('^0+'), '');
  }

  PhoneNetworkResult detect(String value) {
    final local = localDigits(value);
    if (local.isEmpty) {
      return const PhoneNetworkResult(PhoneNetworkStatus.empty);
    }
    if (local.length < _localLength) {
      return const PhoneNetworkResult(PhoneNetworkStatus.incomplete);
    }
    if (local.length == _localLength) {
      final prefix = '0${local.substring(0, 2)}';
      for (final network in _networks) {
        if (network.prefixes.contains(prefix)) {
          return PhoneNetworkResult(PhoneNetworkStatus.known, network);
        }
      }
    }
    return const PhoneNetworkResult(PhoneNetworkStatus.unknown);
  }
}
