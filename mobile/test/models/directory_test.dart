/// Decoding the three lists behind the website's menu.
///
/// The payloads below are the real shape of `GET /api/vendors`, `/api/karigars`
/// and `/api/catalogue`. Pinning them here is mitigation 1 from MOBILE.md's "one
/// real risk": Dart cannot see Express, so a renamed field has to fail on a
/// laptop rather than on a phone in the shop.
///
/// Money and quantities are the part worth pinning hardest. They are
/// `numeric(…)` columns, so they arrive as strings — parsing them as numbers
/// would be a silent zero on a balance the shop is owed.
library;

import 'package:acronix_inventory/src/models/directory.dart';
import 'package:acronix_inventory/src/models/json.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Vendor', () {
    test('reads a balance sent as a numeric string', () {
      final v = Vendor.fromJson({
        'id': 1,
        'name': 'Ramesh Textiles',
        'phone': '9820011223',
        'city': 'Surat',
        'balance': '224100.00',
      });

      expect(v.balance, 224100);
      expect(v.subtitle, 'Surat · 9820011223');
    });

    test('a vendor with neither city nor phone has no subtitle', () {
      final v = Vendor.fromJson({
        'id': 2,
        'name': 'Walk-in',
        'balance': '0.00',
      });
      expect(v.subtitle, '');
      expect(v.balance, 0);
    });

    test('refuses a row with no name rather than showing a blank one', () {
      expect(
        () => Vendor.fromJson({'id': 3, 'balance': '0.00'}),
        throwsA(isA<ApiContractException>()),
      );
    });
  });

  group('KarigarRow', () {
    test('carries what was paid, never a due', () {
      // Money lives on the vendor side only — a karigar has a total paid. The
      // payload has no balance field at all, and the model must not invent one.
      final k = KarigarRow.fromJson({
        'id': 1,
        'name': 'Imran bhai',
        'phone': '9833112233',
        'product_types': ['box', 'tray'],
        'total_paid': '3500.00',
      });

      expect(k.totalPaid, 3500);
      expect(k.subtitle, 'box, tray · 9833112233');
    });

    test('survives a karigar with no product types recorded', () {
      final k = KarigarRow.fromJson({
        'id': 2,
        'name': 'Salim',
        'product_types': null,
        'total_paid': '0.00',
      });
      expect(k.productTypes, isEmpty);
      expect(k.subtitle, '');
    });
  });

  group('CatalogueRow', () {
    Map<String, dynamic> board({Object? low = '100.000'}) => {
      'kind': 'item',
      'id': 2,
      'name': 'Grey Board',
      'category': 'Kagaz',
      'low_stock_qty': low,
      'on_hand': [
        {'unit': 'sheet', 'qty': 50},
      ],
    };

    test('keeps materials and products apart by kind', () {
      expect(CatalogueRow.fromJson(board()).kind, StockKind.item);
      expect(
        CatalogueRow.fromJson({...board(), 'kind': 'product'}).kind,
        StockKind.product,
      );
      expect(StockKind.item.wire, 'item');
      expect(StockKind.product.wire, 'product');
    });

    test('holds stock per unit rather than as one total', () {
      // Metres and sheets have no sum. A material bought in two units has two
      // figures, and collapsing them would invent a number nobody can act on.
      final r = CatalogueRow.fromJson({
        ...board(),
        'on_hand': [
          {'unit': 'meter', 'qty': 20.5},
          {'unit': 'roll', 'qty': 3},
        ],
      });

      expect(r.onHand.map((s) => s.unit), ['meter', 'roll']);
      expect(r.onHand.map((s) => s.qty), [20.5, 3]);
    });

    test('is low only when a threshold was set and stock is under it', () {
      expect(CatalogueRow.fromJson(board()).isLow, isTrue); // 50 of 100
      expect(CatalogueRow.fromJson(board(low: '40.000')).isLow, isFalse);
      // No threshold means the owner never asked to be warned about this one.
      expect(CatalogueRow.fromJson(board(low: null)).isLow, isFalse);
    });

    test('an item with nothing on hand decodes rather than throwing', () {
      final r = CatalogueRow.fromJson({...board(), 'on_hand': []});
      expect(r.onHand, isEmpty);
      expect(r.isLow, isTrue);
    });

    // The edit sheet starts from these, and sends size and design back apart.
    // Sending the composed label instead put "Small · Red" whole into the size
    // column of the product's variant.
    test('keeps each bucket\'s size and design apart for the edit sheet', () {
      final r = CatalogueRow.fromJson({
        ...board(),
        'variant_rows': [
          {'size': 'Small', 'design': 'Red', 'qty': 12},
          {'size': null, 'design': 'Plain', 'qty': -2},
        ],
      });
      expect(r.lines, hasLength(2));
      expect(r.lines[0].toJson(), {
        'size': 'Small',
        'design': 'Red',
        'qty': 12,
      });
      expect(r.lines[1].size, isNull);
      expect(r.lines[1].qty, -2);
    });

    test('a row with no variant_rows has an empty sheet', () {
      expect(CatalogueRow.fromJson(board()).lines, isEmpty);
    });
  });
}
