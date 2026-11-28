import 'json.dart';

/// The three lists behind the website's menu: Vendors, Karigars, Products.
///
/// Each is one page of a `{ data, total, page, pageSize }` response — the same
/// shape every list route in the API returns, which is why one controller drives
/// all three.
///
/// Only the fields a row actually shows are decoded. The rest of the record —
/// notes, GST, timestamps — belongs to the detail page, and pulling it into a
/// list model would mean a field renamed there breaking a screen that never
/// displayed it.

/// Someone the shop buys from. The balance is what is still owed them.
class Vendor {
  const Vendor({
    required this.id,
    required this.name,
    required this.phone,
    required this.city,
    required this.balance,
  });

  final int id;
  final String name;
  final String? phone;
  final String? city;
  final double balance;

  /// "Surat · 9820011223", or whichever half exists.
  String get subtitle =>
      [city, phone].where((s) => s != null && s.isNotEmpty).join(' · ');

  factory Vendor.fromJson(Map<String, dynamic> json) => Vendor(
    id: requireInt(json, 'id', owner: 'Vendor'),
    name: requireString(json, 'name', owner: 'Vendor'),
    phone: json['phone'] as String?,
    city: json['city'] as String?,
    balance: optionalNumber(json['balance']) ?? 0,
  );
}

/// Someone the shop sends work to.
///
/// A karigar has "total paid" and no dues — money lives on the vendor side only.
/// That is the owner's rule, and the list has to read the same way the website's
/// does or the two disagree about what is owed.
class KarigarRow {
  const KarigarRow({
    required this.id,
    required this.name,
    required this.phone,
    required this.productTypes,
    required this.totalPaid,
  });

  final int id;
  final String name;
  final String? phone;
  final List<String> productTypes;
  final double totalPaid;

  String get subtitle => [
    if (productTypes.isNotEmpty) productTypes.join(', '),
    if (phone != null && phone!.isNotEmpty) phone,
  ].join(' · ');

  factory KarigarRow.fromJson(Map<String, dynamic> json) => KarigarRow(
    id: requireInt(json, 'id', owner: 'KarigarRow'),
    name: requireString(json, 'name', owner: 'KarigarRow'),
    phone: json['phone'] as String?,
    productTypes: stringList(json['product_types']),
    totalPaid: optionalNumber(json['total_paid']) ?? 0,
  );
}

/// One line of the catalogue — raw material or finished goods.
///
/// The two share a list because that is what the website does: the owner
/// searching for "Velvet" does not first decide which of two menus it lives
/// under. [kind] is what keeps them apart where it matters, and it is what the
/// API needs back when a row is opened.
enum StockKind {
  item('item', 'Material'),
  product('product', 'Product');

  const StockKind(this.wire, this.label);

  final String wire;
  final String label;

  static StockKind from(String? raw) =>
      raw == 'product' ? StockKind.product : StockKind.item;
}

/// How much of one unit is on hand. Kept per unit rather than summed, because a
/// material bought in meters and in rolls has no single total.
class StockOnHand {
  const StockOnHand({required this.unit, required this.qty});

  final String unit;
  final double qty;

  factory StockOnHand.fromJson(Map<String, dynamic> json) => StockOnHand(
    unit: (json['unit'] as String?) ?? '',
    qty: optionalNumber(json['qty']) ?? 0,
  );
}

/// One bucket of a catalogue record, as the website's sheet shows it.
///
/// Size and design are the two axes for both kinds: on a material the size is
/// the unit (meter, sheet) and the design is the colour; on a product they are
/// the size and design the variant was made with. Kept apart rather than as the
/// composed "Small · Red" label, because the API stores them apart and a label
/// sent back would land whole in the size column.
class SheetLine {
  const SheetLine({this.size, this.design, this.qty});

  final String? size;
  final String? design;
  final double? qty;

  factory SheetLine.fromJson(Map<String, dynamic> json) => SheetLine(
    size: json['size'] as String?,
    design: json['design'] as String?,
    qty: optionalNumber(json['qty']),
  );

  Map<String, dynamic> toJson() => {'size': size, 'design': design, 'qty': qty};
}

class CatalogueRow {
  const CatalogueRow({
    required this.kind,
    required this.id,
    required this.name,
    required this.category,
    required this.onHand,
    required this.lowStockQty,
    this.notes,
    this.units = const [],
    this.lines = const [],
  });

  final StockKind kind;
  final int id;
  final String name;
  final String? category;
  final List<StockOnHand> onHand;
  final double? lowStockQty;
  final String? notes;

  /// Raw material only — the units it is bought in.
  final List<String> units;

  /// Every bucket stock has been held in, including ones now at zero. This is
  /// what the edit sheet starts from.
  final List<SheetLine> lines;

  /// Below the line the owner set for it. Summed across units on purpose: the
  /// threshold is one number, so the comparison has to be too.
  bool get isLow {
    final threshold = lowStockQty;
    if (threshold == null) return false;
    return onHand.fold<double>(0, (sum, s) => sum + s.qty) < threshold;
  }

  factory CatalogueRow.fromJson(Map<String, dynamic> json) => CatalogueRow(
    kind: StockKind.from(json['kind'] as String?),
    id: requireInt(json, 'id', owner: 'CatalogueRow'),
    name: requireString(json, 'name', owner: 'CatalogueRow'),
    category: json['category'] as String?,
    onHand: _onHand(json['on_hand']),
    lowStockQty: optionalNumber(json['low_stock_qty']),
    notes: json['notes'] as String?,
    units: stringList(json['units']),
    lines: _lines(json['variant_rows']),
  );

  static List<SheetLine> _lines(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(SheetLine.fromJson)
        .toList(growable: false);
  }

  static List<StockOnHand> _onHand(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(StockOnHand.fromJson)
        .toList(growable: false);
  }
}

List<String> stringList(Object? raw) {
  if (raw is! List) return const [];
  return raw
      .whereType<String>()
      .where((s) => s.isNotEmpty)
      .toList(growable: false);
}
