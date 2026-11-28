import 'package:flutter/material.dart';

import '../../format.dart' as fmt;
import '../../models/directory.dart';
import '../../theme.dart';
import 'detail_screen.dart';
import 'directory_list.dart';
import 'entity_form.dart';
import 'paged_list.dart';

/// The three menu tabs. Each is the shared list with its own row.
///
/// What each row shows is the one figure that page exists to answer: what a
/// vendor is owed, what a karigar has been paid, what is on the shelf. That is
/// the same split the website makes — money on the vendor side only, a karigar
/// has a total paid and no dues.

/// Open a record's page. True when something there changed, so the list behind
/// knows to go and fetch it again.
Future<bool> openDetail(
  BuildContext context,
  EntityKind kind,
  int id,
  String title,
) async {
  final changed = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => DetailScreen(kind: kind, id: id, title: title),
    ),
  );
  return changed == true;
}

Future<bool> openNew(BuildContext context, EntityKind kind) async {
  final added = await Navigator.of(context).push<FormOutcome>(
    MaterialPageRoute(builder: (_) => EntityForm(kind: kind)),
  );
  return added != null;
}

class VendorsScreen extends StatelessWidget {
  const VendorsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DirectoryList<Vendor>(
      title: 'Vendors',
      noun: 'vendor',
      provider: vendorsProvider,
      onOpen: (context, v) =>
          openDetail(context, EntityKind.vendor, v.id, v.name),
      onAdd: (context) => openNew(context, EntityKind.vendor),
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
      onOpen: (context, k) =>
          openDetail(context, EntityKind.karigar, k.id, k.name),
      onAdd: (context) => openNew(context, EntityKind.karigar),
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
      onOpen: (context, r) => openDetail(context, kindOf(r), r.id, r.name),
      // One list, two tables behind it. Adding has to ask which, because a
      // material comes in units the shop buys and a product comes in sizes it
      // makes, and nothing about the name says which one this is.
      onAdd: _askWhich,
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

  static EntityKind kindOf(CatalogueRow r) =>
      r.kind == StockKind.product ? EntityKind.product : EntityKind.item;

  static Future<bool> _askWhich(BuildContext context) async {
    final kind = await showModalBottomSheet<EntityKind>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.layers_outlined),
              title: const Text('Material'),
              subtitle: const Text('Bought in — cloth, board, foam'),
              onTap: () => Navigator.of(sheetContext).pop(EntityKind.item),
            ),
            ListTile(
              leading: const Icon(Icons.inventory_2_outlined),
              title: const Text('Product'),
              subtitle: const Text('Made and sold — boxes, trays'),
              onTap: () => Navigator.of(sheetContext).pop(EntityKind.product),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (kind == null || !context.mounted) return false;
    return openNew(context, kind);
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
