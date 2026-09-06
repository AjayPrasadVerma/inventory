import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/directory.dart';
import '../auth/auth_controller.dart';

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

      state = SearchResults(
        query: query,
        vendors: found[0].cast<Vendor>(),
        karigars: found[1].cast<KarigarRow>(),
        catalogue: found[2].cast<CatalogueRow>(),
      );
    } catch (err) {
      if (generation != _generation) return;
      state = SearchResults(query: query, error: '$err');
    }
  }
}
