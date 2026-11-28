import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme.dart';
import 'paged_list.dart';

/// The frame the three menu tabs share: a title, a count, a search box, and the
/// rows.
///
/// One widget rather than three near-identical screens. What differs between
/// Vendors, Karigars and Products is a provider and how a row draws — everything
/// around that is the same list behaviour, and three copies of it is three places
/// to fix the next scrolling bug.
class DirectoryList<T> extends ConsumerStatefulWidget {
  const DirectoryList({
    super.key,
    required this.title,
    required this.noun,
    required this.provider,
    required this.itemBuilder,
    required this.onOpen,
    required this.onAdd,
  });

  final String title;

  /// Singular, for the count and the empty state — "vendor", "karigar".
  final String noun;

  final NotifierProvider<PagedListController<T>, PagedList<T>> provider;
  final Widget Function(BuildContext context, T row) itemBuilder;

  /// Tapping a row. A row on a phone is too narrow to carry a menu, so it opens
  /// the page the menu would have led to.
  final Future<bool> Function(BuildContext context, T row) onOpen;

  /// The button that adds one. Returns true when something was added, so the
  /// list can go and fetch it.
  final Future<bool> Function(BuildContext context) onAdd;

  @override
  ConsumerState<DirectoryList<T>> createState() => _DirectoryListState<T>();
}

class _DirectoryListState<T> extends ConsumerState<DirectoryList<T>> {
  final _scroll = ScrollController();
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    _search.dispose();
    super.dispose();
  }

  /// Fetch the next page before the list actually runs out, so scrolling never
  /// stops to wait.
  void _onScroll() {
    if (!_scroll.hasClients) return;
    final remaining = _scroll.position.maxScrollExtent - _scroll.offset;
    if (remaining < 600) {
      ref.read(widget.provider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final list = ref.watch(widget.provider);
    final controller = ref.read(widget.provider.notifier);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.gap * 2,
                AppTheme.gap * 2,
                AppTheme.gap * 2,
                AppTheme.gap,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    widget.title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: AppTheme.gap * 1.5),
                  if (!list.loading)
                    Text(
                      '${list.total}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  const Spacer(),
                  // Beside the title rather than floating at the bottom: the
                  // bottom of this screen already belongs to the tab bar, and a
                  // second round button down there competes with it.
                  IconButton.filledTonal(
                    onPressed: () async {
                      final added = await widget.onAdd(context);
                      if (added) controller.refresh();
                    },
                    icon: const Icon(Icons.add_rounded),
                    iconSize: 22,
                    tooltip: 'Add ${widget.noun}',
                    constraints: const BoxConstraints.tightFor(
                      width: 40,
                      height: 40,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                ],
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
                controller: _search,
                onChanged: controller.search,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search ${widget.title.toLowerCase()}…',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: list.query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded),
                          tooltip: 'Clear',
                          onPressed: () {
                            _search.clear();
                            controller.search('');
                          },
                        ),
                ),
              ),
            ),

            Expanded(child: _body(context, list, controller)),
          ],
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    PagedList<T> list,
    PagedListController<T> controller,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (list.loading && list.rows.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (list.error != null && list.rows.isEmpty) {
      return _Message(
        icon: Icons.cloud_off_rounded,
        text: list.error!,
        action: FilledButton(
          onPressed: controller.refresh,
          child: const Text('Try again'),
        ),
      );
    }

    if (list.isEmpty) {
      return _Message(
        icon: Icons.search_off_rounded,
        text: list.query.isEmpty
            ? 'No ${widget.noun}s yet.'
            : 'No ${widget.noun} matches "${list.query.trim()}".',
      );
    }

    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView.separated(
        controller: _scroll,
        padding: EdgeInsets.fromLTRB(
          AppTheme.gap * 2,
          0,
          AppTheme.gap * 2,
          AppTheme.gap * 2 + AppTheme.tabBarInset(context),
        ),
        // One extra row at the end: either the spinner for the next page, or
        // nothing once every page is in.
        itemCount: list.rows.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: AppTheme.gap),
        itemBuilder: (context, i) {
          if (i == list.rows.length) {
            if (!list.hasMore) return const SizedBox(height: AppTheme.gap * 2);
            return const Padding(
              padding: EdgeInsets.all(AppTheme.gap * 2),
              child: Center(
                child: SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          final row = list.rows[i];
          return Material(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(AppTheme.gap * 1.75),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () async {
                final changed = await widget.onOpen(context, row);
                if (changed) controller.refresh();
              },
              child: widget.itemBuilder(context, row),
            ),
          );
        },
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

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
            if (action != null) ...[
              const SizedBox(height: AppTheme.gap * 2.5),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// One row, shaped the way every list in this app shapes one: a name, what
/// distinguishes it underneath, and the one number that matters on the right.
class DirectoryTile extends StatelessWidget {
  const DirectoryTile({
    super.key,
    required this.name,
    required this.subtitle,
    this.trailing,
    this.trailingLabel,
    this.tone,
    this.badge,
  });

  final String name;
  final String subtitle;

  /// The figure the row exists to show — a balance, a total paid, what is on
  /// hand. Null when the row has none.
  final String? trailing;
  final String? trailingLabel;
  final Color? tone;
  final Widget? badge;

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
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (badge != null) ...[
                      const SizedBox(width: AppTheme.gap),
                      badge!,
                    ],
                  ],
                ),
                if (subtitle.isNotEmpty) ...[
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
          if (trailing != null) ...[
            const SizedBox(width: AppTheme.gap * 1.5),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  trailing!,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: tone ?? scheme.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (trailingLabel != null)
                  Text(
                    trailingLabel!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
