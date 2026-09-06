import 'package:flutter/material.dart';

import '../../format.dart' as fmt;
import '../../models/directory.dart';
import '../../theme.dart';
import 'directory_list.dart';

import 'paged_list.dart';

/// The three menu tabs. Each is the shared list with its own row.
///
/// What each row shows is the one figure that page exists to answer: what a
/// vendor is owed, what a karigar has been paid, what is on the shelf. That is
/// the same split the website makes — money on the vendor side only, a karigar
/// has a total paid and no dues.

class VendorsScreen extends StatelessWidget {
  const VendorsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DirectoryList<Vendor>(
      title: 'Vendors',
      noun: 'vendor',
      provider: vendorsProvider,
      itemBuilder: (context, v) => DirectoryTile(
        name: v.name,
        subtitle: v.subtitle,
        trailing: v.balance == 0 ? null : fmt.rupees(v.balance),
        trailingLabel: v.balance == 0 ? null : 'due',
        // Owing money is the state worth spotting from across the room; settled
        // is not, so it says nothing at all rather than a grey zero.
        tone: scheme.warnColor,
      ),
    );
  }
}

class KarigarsScreen extends StatelessWidget {
  const KarigarsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DirectoryList<KarigarRow>(
      title: 'Karigars',
      noun: 'karigar',
      provider: karigarsProvider,
      itemBuilder: (context, k) => DirectoryTile(
        name: k.name,
        subtitle: k.subtitle,
        trailing: k.totalPaid == 0 ? null : fmt.rupees(k.totalPaid),
        trailingLabel: k.totalPaid == 0 ? null : 'paid',
        tone: scheme.payColor,
      ),
    );
  }
}

class ProductsScreen extends StatelessWidget {
  const ProductsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DirectoryList<CatalogueRow>(
      title: 'Products',
      noun: 'product',
      provider: catalogueProvider,
      itemBuilder: (context, r) => DirectoryTile(
        name: r.name,
        subtitle: [
          r.kind.label,
          if (r.category != null && r.category!.isNotEmpty) r.category!,
        ].join(' · '),
        trailing: _stock(r),
        trailingLabel: r.isLow ? 'low' : 'on hand',
        tone: r.isLow ? scheme.lowColor : scheme.inColor,
        badge: r.isLow
            ? Icon(Icons.error_rounded, size: 16, color: scheme.lowColor)
            : null,
      ),
    );
  }

  /// "140 pcs", or "60 sheet · 20 meter" for a material bought in two units.
  /// Never summed across units — metres and sheets have no total.
  static String? _stock(CatalogueRow r) {
    if (r.onHand.isEmpty) return null;
    return r.onHand
        .map((s) => '${fmt.qty(s.qty)}${s.unit.isEmpty ? '' : ' ${s.unit}'}')
        .join(' · ');
  }
}
