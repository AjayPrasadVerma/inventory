import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/directory.dart';
import '../../models/json.dart';
import '../auth/auth_controller.dart';

/// One page of a list, and what the screen needs to draw around it.
///
/// Vendors, karigars and the catalogue are three routes with one response shape
/// — `{ data, total, page, pageSize }` — so they get one controller rather than
/// three that drift apart. What differs is the path and how a row decodes, and
/// those are the two things a subclass supplies.
class PagedList<T> {
  const PagedList({
    this.rows = const [],
    this.total = 0,
    this.query = '',
    this.loading = true,
    this.loadingMore = false,
    this.error,
  });

  final List<T> rows;

  /// What the server says exists, which is more than [rows] until every page has
  /// been fetched. It is also what the header counts — "6 products", not "the 6
  /// scrolled to so far".
  final int total;

  final String query;
  final bool loading;
  final bool loadingMore;
  final String? error;

  bool get hasMore => rows.length < total;
  bool get isEmpty => !loading && error == null && rows.isEmpty;

  PagedList<T> copyWith({
    List<T>? rows,
    int? total,
    String? query,
    bool? loading,
    bool? loadingMore,
    String? error,
    bool clearError = false,
  }) => PagedList<T>(
    rows: rows ?? this.rows,
    total: total ?? this.total,
    query: query ?? this.query,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: clearError ? null : (error ?? this.error),
  );
}

abstract class PagedListController<T> extends Notifier<PagedList<T>> {
  /// The API path, without a query string.
  String get path;

  T decode(Map<String, dynamic> json);

  /// Big enough that the first screenful is never short, small enough that a
  /// slow link still paints something.
  static const pageSize = 30;

  Timer? _debounce;
  int _generation = 0;

  @override
  PagedList<T> build() {
    ref.onDispose(() => _debounce?.cancel());
    // Queued, not called: `_fetch` sets `state` before its first await, and
    // `state` does not exist until this build has returned it. Calling straight
    // through threw "Tried to read the state of an uninitialized provider" the
    // moment a tab was opened. A microtask runs the instant this returns.
    Future.microtask(() => _fetch(page: 1, query: ''));
    // `PagedList<T>()`, never `const PagedList()`. A const expression is built
    // at compile time, where `T` does not exist yet, so the constant comes out
    // as `PagedList<Never>` — and the first page of real rows then fails to
    // assign with "List<Vendor> is not a subtype of List<Never>".
    return PagedList<T>();
  }

  /// Search as it is typed, one request per settled word.
  void search(String value) {
    state = state.copyWith(query: value);
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 220),
      () => _fetch(page: 1, query: value),
    );
  }

  Future<void> refresh() => _fetch(page: 1, query: state.query);

  /// The next page, when the list has been scrolled to its end.
  Future<void> loadMore() {
    if (state.loading || state.loadingMore || !state.hasMore) {
      return Future.value();
    }
    state = state.copyWith(loadingMore: true);
    return _fetch(
      page: (state.rows.length ~/ pageSize) + 1,
      query: state.query,
      append: true,
    );
  }

  Future<void> _fetch({
    required int page,
    required String query,
    bool append = false,
  }) async {
    // A slow first page landing after a fast second one would show the wrong
    // list under the right search term.
    final generation = ++_generation;
    if (!append) state = state.copyWith(loading: true, clearError: true);

    try {
      final body = await ref
          .read(apiClientProvider)
          .get(
            path,
            query: {
              'page': page,
              'pageSize': pageSize,
              if (query.trim().isNotEmpty) 'search': query.trim(),
            },
          );
      if (generation != _generation) return;

      final raw = body['data'];
      if (raw is! List) {
        throw ApiContractException(
          '$path: expected a list at "data", saw ${raw.runtimeType}.',
        );
      }
      final page0 = raw
          .whereType<Map<String, dynamic>>()
          .map(decode)
          .toList(growable: false);

      state = state.copyWith(
        rows: append ? [...state.rows, ...page0] : page0,
        total: optionalNumber(body['total'])?.toInt() ?? page0.length,
        loading: false,
        loadingMore: false,
        clearError: true,
      );
    } catch (err) {
      if (generation != _generation) return;
      state = state.copyWith(
        loading: false,
        loadingMore: false,
        error: err is ApiContractException ? err.message : '$err',
      );
    }
  }
}

class VendorsController extends PagedListController<Vendor> {
  @override
  String get path => '/vendors';

  @override
  Vendor decode(Map<String, dynamic> json) => Vendor.fromJson(json);
}

class KarigarsController extends PagedListController<KarigarRow> {
  @override
  String get path => '/karigars';

  @override
  KarigarRow decode(Map<String, dynamic> json) => KarigarRow.fromJson(json);
}

/// Raw material and finished goods, from the one route that serves both — the
/// same call the website's Products page makes.
class CatalogueController extends PagedListController<CatalogueRow> {
  @override
  String get path => '/catalogue';

  @override
  CatalogueRow decode(Map<String, dynamic> json) => CatalogueRow.fromJson(json);
}

final vendorsProvider = NotifierProvider<VendorsController, PagedList<Vendor>>(
  VendorsController.new,
);

final karigarsProvider =
    NotifierProvider<KarigarsController, PagedList<KarigarRow>>(
      KarigarsController.new,
    );

final catalogueProvider =
    NotifierProvider<CatalogueController, PagedList<CatalogueRow>>(
      CatalogueController.new,
    );

/// Make the three tabs fetch again after anything is recorded or deleted.
///
/// The lists live for as long as the app does, so a tab opened once kept the
/// rows it first loaded: issue 17 sheets of foam from the dashboard and the
/// Products tab still said 60. An IN or OUT moves stock (Products), and money
/// moves a vendor's due or a karigar's total paid (Vendors, Karigars), so all
/// three are dropped rather than guessing which one a save touched. A tab never
/// opened is not fetched by this — it loads when it is first shown.
void refreshShopLists(WidgetRef ref) {
  ref
    ..invalidate(vendorsProvider)
    ..invalidate(karigarsProvider)
    ..invalidate(catalogueProvider);
}
