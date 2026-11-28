import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../format.dart' as fmt;
import '../../models/directory.dart';
import '../../theme.dart';
import '../directory/directory_list.dart';
import '../directory/directory_screens.dart';
import '../directory/entity_form.dart';
import 'search_controller.dart';

/// One box, every list.
///
/// Each tab searches its own kind. This answers the question the tabs cannot:
/// the owner has a name in mind and does not yet know whether it belongs to a
/// vendor, a karigar or a bolt of cloth. Results stay grouped — a person and a
/// material are not comparable, and sorting them together would put "Silk"
/// between two people.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final results = ref.watch(searchProvider);
    final search = ref.read(searchProvider.notifier);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          // Left, like the title on every other tab — a Column centres its
          // children by default, and one centred heading in five reads as a
          // different screen.
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.gap * 2,
                AppTheme.gap * 2,
                AppTheme.gap * 2,
                AppTheme.gap,
              ),
              child: Text(
                'Search',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.gap * 2,
                0,
                AppTheme.gap * 2,
                AppTheme.gap,
              ),
              child: TextField(
                controller: _controller,
                onChanged: search.search,
                textInputAction: TextInputAction.search,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  hintText: 'A vendor, a karigar, a material…',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: results.isIdle
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded),
                          tooltip: 'Clear',
                          onPressed: () {
                            _controller.clear();
                            search.search('');
                          },
                        ),
                ),
              ),
            ),
            Expanded(child: _body(context, results)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, SearchResults r) {
    final scheme = Theme.of(context).colorScheme;

    if (r.isIdle) {
      final recent = ref.watch(searchHistoryProvider).value ?? const <String>[];
      if (recent.isEmpty) {
        return const _Note(
          icon: Icons.search_rounded,
          text:
              'Type a name to look through vendors, karigars and products at '
              'once.',
        );
      }
      return _Recent(
        terms: recent,
        onPick: (term) {
          _controller.text = term;
          ref.read(searchProvider.notifier).search(term);
        },
        onForget: (term) =>
            ref.read(searchHistoryProvider.notifier).forget(term),
        onClear: () => ref.read(searchHistoryProvider.notifier).clear(),
      );
    }
    if (r.loading) return const Center(child: CircularProgressIndicator());
    if (r.error != null) {
      return _Note(icon: Icons.cloud_off_rounded, text: r.error!);
    }
    if (r.isEmpty) {
      return _Note(
        icon: Icons.search_off_rounded,
        text: 'Nothing matches "${r.query.trim()}".',
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppTheme.gap * 2,
        0,
        AppTheme.gap * 2,
        AppTheme.gap * 2 + AppTheme.tabBarInset(context),
      ),
      children: [
        if (r.vendors.isNotEmpty)
          _Group(
            title: 'Vendors',
            children: [
              for (final v in r.vendors)
                _Hit(
                  onOpen: () =>
                      openDetail(context, EntityKind.vendor, v.id, v.name),
                  child: DirectoryTile(
                    name: v.name,
                    subtitle: v.subtitle,
                    trailing: v.balance == 0 ? null : fmt.rupees(v.balance),
                    trailingLabel: v.balance == 0 ? null : 'due',
                    tone: scheme.warnColor,
                  ),
                ),
            ],
          ),
        if (r.karigars.isNotEmpty)
          _Group(
            title: 'Karigars',
            children: [
              for (final k in r.karigars)
                _Hit(
                  onOpen: () =>
                      openDetail(context, EntityKind.karigar, k.id, k.name),
                  child: DirectoryTile(
                    name: k.name,
                    subtitle: k.subtitle,
                    trailing: k.totalPaid == 0 ? null : fmt.rupees(k.totalPaid),
                    trailingLabel: k.totalPaid == 0 ? null : 'paid',
                    tone: scheme.payColor,
                  ),
                ),
            ],
          ),
        if (r.catalogue.isNotEmpty)
          _Group(
            title: 'Products',
            children: [
              for (final c in r.catalogue)
                _Hit(
                  onOpen: () => openDetail(
                    context,
                    ProductsScreen.kindOf(c),
                    c.id,
                    c.name,
                  ),
                  child: DirectoryTile(
                    name: c.name,
                    subtitle: [
                      c.kind.label,
                      if (c.category != null && c.category!.isNotEmpty)
                        c.category!,
                    ].join(' · '),
                    trailing: _stock(c),
                    trailingLabel: c.isLow ? 'low' : 'on hand',
                    tone: c.isLow ? scheme.lowColor : scheme.inColor,
                  ),
                ),
            ],
          ),
      ],
    );
  }

  static String? _stock(CatalogueRow r) {
    if (r.onHand.isEmpty) return null;
    return r.onHand
        .map((s) => '${fmt.qty(s.qty)}${s.unit.isEmpty ? '' : ' ${s.unit}'}')
        .join(' · ');
  }
}

/// A result that opens its record, the same as a row in its own tab does.
class _Hit extends StatelessWidget {
  const _Hit({required this.onOpen, required this.child});

  final Future<bool> Function() onOpen;
  final Widget child;

  @override
  Widget build(BuildContext context) => InkWell(onTap: onOpen, child: child);
}

/// One kind of result, under its name.
class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.gap * 0.5,
            AppTheme.gap * 1.5,
            0,
            AppTheme.gap,
          ),
          child: Row(
            children: [
              Text(
                title.toUpperCase(),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: AppTheme.gap),
              Text(
                '${children.length}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        for (final child in children) ...[
          Material(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(AppTheme.gap * 1.75),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
          const SizedBox(height: AppTheme.gap),
        ],
      ],
    );
  }
}

/// What was looked for before, as a shortcut back to it.
///
/// Only searches that found something are kept, so every row here is one that
/// worked. Struck off individually as well as all at once — a name typed by
/// mistake that happened to match should not sit at the top of the list for the
/// rest of the week.
class _Recent extends StatelessWidget {
  const _Recent({
    required this.terms,
    required this.onPick,
    required this.onForget,
    required this.onClear,
  });

  final List<String> terms;
  final ValueChanged<String> onPick;
  final ValueChanged<String> onForget;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppTheme.gap * 2,
        0,
        AppTheme.gap * 2,
        AppTheme.gap * 2 + AppTheme.tabBarInset(context),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.gap * 0.5,
            AppTheme.gap * 1.5,
            0,
            AppTheme.gap,
          ),
          child: Row(
            children: [
              Text(
                'RECENT',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              TextButton(onPressed: onClear, child: const Text('Clear')),
            ],
          ),
        ),
        // Material, not a decorated Container: ListTile paints its tap ripple on
        // the nearest Material, and a Container in between hid it (Flutter says
        // so in debug as "ink splashes may be invisible").
        Material(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(AppTheme.gap * 1.75),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < terms.length; i++) ...[
                if (i > 0) Divider(height: 1, color: scheme.outlineVariant),
                ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.history_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: Text(terms[i]),
                  trailing: IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    tooltip: 'Forget',
                    color: scheme.onSurfaceVariant,
                    onPressed: () => onForget(terms[i]),
                  ),
                  onTap: () => onPick(terms[i]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.gap * 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: scheme.onSurfaceVariant),
            const SizedBox(height: AppTheme.gap * 2),
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
