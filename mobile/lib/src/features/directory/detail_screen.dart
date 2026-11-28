import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_client.dart';
import '../../format.dart' as fmt;
import '../../models/directory.dart';
import '../../models/json.dart';
import '../../theme.dart';
import '../auth/auth_controller.dart';
import 'entity_form.dart';

/// What one record looks like on its own page.
///
/// The website calls this a hub: the record at the top, its money or its stock
/// under it, and Edit and Remove attached to it rather than to a row in a list.
/// This is the same idea on a phone — a row is too narrow to carry a menu, so
/// tapping it opens the thing the menu would have led to.
///
/// The three kinds answer different questions, so they load different things: a
/// vendor's bills and what is still owed, a karigar's payments, a material's
/// movements. What they share is the frame.
class DetailScreen extends ConsumerStatefulWidget {
  const DetailScreen({
    super.key,
    required this.kind,
    required this.id,
    required this.title,
  });

  final EntityKind kind;
  final int id;

  /// Shown while the record is still loading, so the page has a name from the
  /// moment it opens rather than a blank bar.
  final String title;

  @override
  ConsumerState<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends ConsumerState<DetailScreen> {
  Map<String, dynamic>? _record;
  Map<String, dynamic>? _detail;

  /// A material or product as the catalogue list returns it — the only reply
  /// that carries its size/design buckets, which is what Edit starts from.
  CatalogueRow? _catalogue;
  bool _loading = true;
  String? _error;

  /// The name to look the record up by. Starts as the row's, and follows a
  /// rename, since the catalogue is found by searching for it.
  late String _name = widget.title;

  /// True once something was saved or removed, so the list behind can refresh.
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// The record itself, and the one thing this kind is looked at for.
  String get _detailPath => switch (widget.kind) {
    EntityKind.vendor => '/vendors/${widget.id}/ledger',
    EntityKind.karigar => '/karigars/${widget.id}/ledger',
    EntityKind.item => '/items/${widget.id}/stock',
    EntityKind.product => '/products/${widget.id}/stock',
  };

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = ref.read(apiClientProvider);
    try {
      // Both at once — the header and the body of the page appear together
      // rather than the page growing under the reader.
      final results = await Future.wait([
        widget.kind.isCatalogue
            ? _findInCatalogue(api)
            : api
                  .get('${widget.kind.path}/${widget.id}')
                  .then((r) => r['data'] as Map<String, dynamic>?),
        api.get(_detailPath).then((r) => r['data'] as Map<String, dynamic>?),
      ]);
      if (!mounted) return;
      final record = results[0];
      setState(() {
        _record = record;
        _catalogue = widget.kind.isCatalogue && record != null
            ? CatalogueRow.fromJson(record)
            : null;
        _detail = results[1];
        _loading = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = err is ApiContractException ? err.message : '$err';
        _loading = false;
      });
    }
  }

  /// The catalogue list has no lookup by id, so search for the name in the
  /// right kind and take the row with this id. Items and products have separate
  /// id sequences, which is why the kind goes along.
  Future<Map<String, dynamic>?> _findInCatalogue(ApiClient api) async {
    final res = await api.get(
      '/catalogue',
      query: {'kind': widget.kind.wire, 'search': _name, 'pageSize': 100},
    );
    final rows = res['data'];
    if (rows is List) {
      for (final r in rows.whereType<Map<String, dynamic>>()) {
        if (r['id'] == widget.id) return r;
      }
    }
    throw ApiContractException('${widget.kind.label} "$_name" was not found');
  }

  Future<void> _edit() async {
    final record = _record;
    if (record == null) return;
    final outcome = await Navigator.of(context).push<FormOutcome>(
      MaterialPageRoute(
        builder: (_) => widget.kind.isCatalogue
            ? EntityForm(kind: widget.kind, catalogue: _catalogue)
            : EntityForm(kind: widget.kind, existing: record),
      ),
    );
    if (outcome == null || !mounted) return;
    _changed = true;
    // A removal leaves nothing to come back to. It has to be told rather than
    // discovered: removing only hides a record, and `GET /:id` still answers.
    if (outcome == FormOutcome.removed) {
      Navigator.of(context).pop(true);
      return;
    }
    // A rename changes what the catalogue has to be searched for.
    try {
      final fresh = await ref
          .read(apiClientProvider)
          .get('${widget.kind.path}/${widget.id}');
      final name = (fresh['data'] as Map<String, dynamic>?)?['name'];
      if (name is String) _name = name;
    } catch (_) {
      // The reload below reports whatever went wrong.
    }
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('${_record?['name'] ?? widget.title}'),
          actions: [
            if (_record != null)
              TextButton.icon(
                onPressed: _edit,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit'),
              ),
          ],
        ),
        body: _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.gap * 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_off_rounded,
                size: 40,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: AppTheme.gap * 2),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: AppTheme.gap * 2.5),
              FilledButton(onPressed: _load, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(AppTheme.gap * 2),
        children: [
          _Facts(kind: widget.kind, record: _record ?? const {}),
          const SizedBox(height: AppTheme.gap * 2),
          ..._detailSections(context),
        ],
      ),
    );
  }

  List<Widget> _detailSections(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final detail = _detail;
    if (detail == null) return const [];

    switch (widget.kind) {
      case EntityKind.vendor:
        final totals = detail['totals'] as Map<String, dynamic>? ?? const {};
        return [
          _Totals(
            entries: [
              ('Purchased', optionalNumber(totals['purchases']) ?? 0, null),
              ('Paid', optionalNumber(totals['paid']) ?? 0, scheme.inColor),
              (
                'Outstanding',
                optionalNumber(totals['outstanding']) ?? 0,
                scheme.warnColor,
              ),
            ],
          ),
          _Section(
            title: 'Bills',
            rows: [
              for (final b in _list(detail['bills']))
                _LineRow(
                  title: 'Bill ${b['bill_no'] ?? b['id']}',
                  subtitle: '${b['date'] ?? ''}',
                  trailing: fmt.rupees(optionalNumber(b['total']) ?? 0),
                ),
            ],
            empty: 'No bills recorded yet.',
          ),
          _Section(
            title: 'Payments',
            rows: [
              for (final p in _list(detail['unlinked']))
                _LineRow(
                  title: '${p['note'] ?? p['method'] ?? 'Payment'}',
                  subtitle: '${p['date'] ?? ''}',
                  trailing: fmt.rupees(optionalNumber(p['amount']) ?? 0),
                  tone: scheme.payColor,
                ),
            ],
            empty: 'Nothing paid yet.',
          ),
        ];

      case EntityKind.karigar:
        final totals = detail['totals'] as Map<String, dynamic>? ?? const {};
        return [
          // A karigar has a total paid and no dues — money lives on the vendor
          // side only. Showing an "outstanding" here would invent one.
          _Totals(
            entries: [
              ('Jobs', optionalNumber(totals['jobs']) ?? 0, null),
              ('Paid', optionalNumber(totals['paid']) ?? 0, scheme.payColor),
            ],
            money: const [false, true],
          ),
          _Section(
            title: 'Payments',
            rows: [
              for (final p in _list(detail['unlinked']))
                _LineRow(
                  title: '${p['note'] ?? p['method'] ?? 'Payment'}',
                  subtitle: '${p['date'] ?? ''}',
                  trailing: fmt.rupees(optionalNumber(p['amount']) ?? 0),
                  tone: scheme.payColor,
                ),
            ],
            empty: 'Nothing paid yet.',
          ),
        ];

      case EntityKind.item:
      case EntityKind.product:
        return [
          _Section(
            title: 'On hand',
            rows: [
              for (final s in _list(detail['onHand']))
                _LineRow(
                  title: [
                    s['variant'],
                    s['unit'],
                  ].whereType<String>().join(' · '),
                  subtitle: '',
                  trailing: fmt.qty(optionalNumber(s['qty']) ?? 0),
                  tone: (optionalNumber(s['qty']) ?? 0) < 0
                      ? scheme.warnColor
                      : scheme.inColor,
                ),
            ],
            empty: 'Nothing on hand.',
          ),
          _Section(
            title: 'Movements',
            rows: [
              for (final e in _list(detail['entries']))
                _LineRow(
                  title: _reason('${e['reason'] ?? ''}'),
                  subtitle: [
                    e['date'],
                    e['party'],
                    e['variant'],
                  ].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
                  trailing:
                      '${(optionalNumber(e['qty']) ?? 0) > 0 ? '+' : ''}'
                      '${fmt.qty(optionalNumber(e['qty']) ?? 0)}'
                      '${e['unit'] == null ? '' : ' ${e['unit']}'}',
                  tone: (optionalNumber(e['qty']) ?? 0) < 0
                      ? scheme.outColor
                      : scheme.inColor,
                ),
            ],
            empty: 'Nothing has moved yet.',
          ),
        ];
    }
  }

  static List<Map<String, dynamic>> _list(Object? raw) =>
      raw is List ? raw.whereType<Map<String, dynamic>>().toList() : const [];

  /// The wire names for why stock moved, in the words the shop uses.
  static String _reason(String raw) => switch (raw) {
    'purchase' => 'Purchased',
    // The karigar entry sheet (migration 010) books under its own names; the
    // job_* ones are what older jobs left behind. Both mean the same to the shop.
    'job_issue' || 'karigar_out' => 'Material issued',
    'job_receipt' || 'karigar_in' => 'Goods received',
    'job_return' => 'Returned by karigar',
    'adjustment' => 'Adjusted',
    'opening' => 'Opening stock',
    'sale' => 'Sold',
    _ => raw.isEmpty ? 'Moved' : raw.replaceAll('_', ' '),
  };
}

/// The record's own fields, as a plain list of label and value.
class _Facts extends StatelessWidget {
  const _Facts({required this.kind, required this.record});

  final EntityKind kind;
  final Map<String, dynamic> record;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final facts = <(String, String)>[
      if (kind == EntityKind.vendor || kind == EntityKind.karigar)
        ('Phone', '${record['phone'] ?? ''}'),
      if (kind == EntityKind.vendor) ...[
        ('City', '${record['city'] ?? ''}'),
        ('Address', '${record['address'] ?? ''}'),
        ('GST', '${record['gst_no'] ?? ''}'),
      ],
      if (kind == EntityKind.item || kind == EntityKind.product) ...[
        ('Category', '${record['category'] ?? ''}'),
        if (kind == EntityKind.item)
          ('Units', _strings(record['units']).join(', ')),
        (
          'Warn below',
          record['low_stock_qty'] == null
              ? ''
              : fmt.qty(optionalNumber(record['low_stock_qty']) ?? 0),
        ),
      ],
      ('Notes', '${record['notes'] ?? ''}'),
    ].where((f) => f.$2.trim().isNotEmpty).toList();

    if (facts.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.gap * 2,
        vertical: AppTheme.gap * 0.5,
      ),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.gap * 1.75),
      ),
      child: Column(
        children: [
          for (final f in facts)
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppTheme.gap * 1.25,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 96,
                    child: Text(
                      f.$1,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      f.$2,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static List<String> _strings(Object? raw) =>
      raw is List ? raw.whereType<String>().toList() : const [];
}

/// The two or three figures the page exists to answer.
class _Totals extends StatelessWidget {
  const _Totals({required this.entries, this.money});

  final List<(String, double, Color?)> entries;

  /// Which of them are rupees. Defaults to all — a count of jobs is the
  /// exception, not the rule.
  final List<bool>? money;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Row(
      children: [
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const SizedBox(width: AppTheme.gap),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.gap * 1.5,
                vertical: AppTheme.gap * 1.5,
              ),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(AppTheme.gap * 1.75),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entries[i].$1.toUpperCase(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    (money?[i] ?? true)
                        ? fmt.rupees(entries[i].$2)
                        : fmt.qty(entries[i].$2),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: entries[i].$3 ?? scheme.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.rows,
    required this.empty,
  });

  final String title;
  final List<Widget> rows;
  final String empty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(top: AppTheme.gap * 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(
              left: AppTheme.gap * 0.5,
              bottom: AppTheme.gap,
            ),
            child: Text(
              title.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(AppTheme.gap * 1.75),
            ),
            clipBehavior: Clip.antiAlias,
            child: rows.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(AppTheme.gap * 2),
                    child: Text(
                      empty,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < rows.length; i++) ...[
                        if (i > 0)
                          Divider(height: 1, color: scheme.outlineVariant),
                        rows[i],
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.tone,
  });

  final String title;
  final String subtitle;
  final String trailing;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.gap * 2,
        vertical: AppTheme.gap * 1.5,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppTheme.gap * 1.5),
          Text(
            trailing,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: tone ?? scheme.onSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
