import 'package:flutter/material.dart';

import '../../theme.dart';

/// One destination in the bar.
class TabItem {
  const TabItem({required this.label, required this.icon});

  final String label;

  /// One glyph, in one weight, for both states. Swapping an outline for a filled
  /// version on selection reads as the bar changing its icons; colour and the
  /// panel behind it are what say which tab you are on.
  final IconData icon;
}

/// The bar the app is navigated by.
///
/// It floats rather than sitting flush: a rounded strip inset from all three
/// edges, with the selected tab lifted onto a rounded panel of its own. That is
/// the shape the owner asked for, and it earns the inset — a bar hard against
/// the bottom of a phone with a gesture bar has its labels crowded by it.
///
/// Built rather than taken from Material's `NavigationBar`, which draws its pill
/// behind the icon alone, leaves the label outside it, and always spans the full
/// width of the screen.
class BottomTabs extends StatelessWidget {
  const BottomTabs({
    super.key,
    required this.items,
    required this.index,
    required this.onSelected,
  });

  final List<TabItem> items;
  final int index;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppTheme.gap * 1.5,
          0,
          AppTheme.gap * 1.5,
          AppTheme.gap,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(AppTheme.gap * 3),
            border: Border.all(color: scheme.outlineVariant),
            // Enough to lift it off the page behind, not enough to look stuck on.
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppTheme.gap * 0.75),
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: _Tab(
                      item: items[i],
                      selected: i == index,
                      onTap: () => onSelected(i),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.item, required this.selected, required this.onTap});

  final TabItem item;
  final bool selected;
  final VoidCallback onTap;

  static const _radius = 18.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tone = selected ? scheme.primary : scheme.onSurfaceVariant;

    return Semantics(
      selected: selected,
      button: true,
      label: item.label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(_radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(
              vertical: AppTheme.gap,
              horizontal: AppTheme.gap * 0.5,
            ),
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primary.withValues(alpha: 0.14)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(_radius),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(item.icon, size: 23, color: tone),
                const SizedBox(height: 3),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  // Four labels across a phone. Pinned against the system text
                  // scale, which on a large-text device turns "Dashboard" into
                  // "Das…" and leaves the bar unreadable.
                  textScaler: const TextScaler.linear(1),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    height: 1.1,
                    letterSpacing: 0.1,
                    color: tone,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
