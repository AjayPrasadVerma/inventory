import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/directory.dart';
import '../auth/auth_controller.dart';

/// The last few things looked for, kept on the phone.
///
/// On the device rather than the server: it is a convenience, not a record, and
/// the shop's link is slow enough that a round trip to show what you typed
/// yesterday would be worse than not showing it. Nothing here is sensitive — a
/// vendor's name is on every bill in the shop.
class SearchHistory extends AsyncNotifier<List<String>> {
  static const _key = 'search.recent';

  /// Enough to cover a working day's repeats, few enough to stay a shortcut
  /// rather than a list to read.
  static const _keep = 8;

  @override
  Future<List<String>> build() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_key) ?? const [];
  }

  Future<void> remember(String term) async {
    final v = term.trim();
    if (v.isEmpty) return;
    final current = state.value ?? const <String>[];
    // Most recent first, and the same search twice moves rather than repeats.
    final next = [
      v,
      ...current.where((e) => e.toLowerCase() != v.toLowerCase()),
    ].take(_keep).toList();
    if (_same(next, current)) return;

    state = AsyncValue.data(next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, next);
  }

  Future<void> forget(String term) async {
    final next = (state.value ?? const <String>[])
        .where((e) => e != term)
        .toList();
    state = AsyncValue.data(next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, next);
  }

  Future<void> clear() async {
    state = const AsyncValue.data([]);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }

  static bool _same(List<String> a, List<String> b) =>
      a.length == b.length && !a.indexed.any((e) => b[e.$1] != e.$2);
}

final searchHistoryProvider =
    AsyncNotifierProvider<SearchHistory, List<String>>(SearchHistory.new);

/// What one search across the whole shop found.
///
/// Three lists rather than one merged one: a vendor, a karigar and a bolt of
/// cloth are not comparable, and interleaving them by name would put "Silk"
/// between two people. Grouped, the answer to "where have I seen this name" is
/// one glance.
class SearchResults {
  const SearchResults({
    this.query = '',
    this.vendors = const [],
    this.karigars = const [],
    this.catalogue = const [],
    this.loading = false,
    this.error,
  });

  final String query;
  final List<Vendor> vendors;
  final List<KarigarRow> karigars;
  final List<CatalogueRow> catalogue;
  final bool loading;
  final String? error;

  int get count => vendors.length + karigars.length + catalogue.length;
  bool get isEmpty => count == 0;

  /// Nothing typed yet — a different screen from "nothing found".
  bool get isIdle => query.trim().isEmpty;
}

/// One box that searches vendors, karigars and the catalogue at once.
///
/// Each tab already searches its own list. This is for the other question: the
/// owner has a name and does not yet know which of the three it belongs to,
/// which is most of what a search is for on a phone.
final searchProvider = NotifierProvider<GlobalSearch, SearchResults>(
  GlobalSearch.new,
);

class GlobalSearch extends Notifier<SearchResults> {
  Timer? _debounce;
  int _generation = 0;

  /// Enough of each kind to recognise the one you meant, few enough that all
  /// three groups fit on a screen. The tab for that kind is where a long list
  /// belongs.
  static const _perKind = 5;

  @override
  SearchResults build() {
    ref.onDispose(() => _debounce?.cancel());
    return const SearchResults();
  }

  void search(String value) {
    state = SearchResults(query: value, loading: value.trim().isNotEmpty);
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      // Nothing to ask the server, and a stale answer must not arrive and
      // repopulate a box the owner has just cleared.
      _generation++;
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 260), () => _run(value));
  }

  Future<void> _run(String query) async {
    final generation = ++_generation;
    final api = ref.read(apiClientProvider);
    final term = query.trim();

    Future<List<T>> find<T>(
      String path,
      T Function(Map<String, dynamic>) decode,
    ) async {
      final body = await api.get(
        path,
        query: {'page': 1, 'pageSize': _perKind, 'search': term},
      );
      final raw = body['data'];
      if (raw is! List) return const [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(decode)
          .toList(growable: false);
    }

    try {
      // All three at once. One after another would be three round trips on the
      // shop's link before the first result appeared.
      final found = await Future.wait([
        find('/vendors', Vendor.fromJson),
        find('/karigars', KarigarRow.fromJson),
        find('/catalogue', CatalogueRow.fromJson),
      ]);
      if (generation != _generation) return;

      final results = SearchResults(
        query: query,
        vendors: found[0].cast<Vendor>(),
        karigars: found[1].cast<KarigarRow>(),
        catalogue: found[2].cast<CatalogueRow>(),
      );
      state = results;

      // Only a search that found something. A term that matched nothing is a
      // typo or a name the shop does not have, and offering it back as a
      // shortcut would be offering the mistake again.
      if (!results.isEmpty) {
        unawaited(ref.read(searchHistoryProvider.notifier).remember(term));
      }
    } catch (err) {
      if (generation != _generation) return;
      state = SearchResults(query: query, error: '$err');
    }
  }
}
