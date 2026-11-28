// The day feed's events. What is pinned here is what Delete depends on: an
// entry is addressed as /karigars/:partyId/entries/:id, so both have to decode.
import 'package:acronix_inventory/src/models/activity.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> receipt({Object? partyId = 7}) => {
  'kind': 'receipt',
  'id': 4,
  'party': 'Farhan Ustad',
  'party_id': partyId,
  'ref': 'Item in',
  'amount': null,
  'lines': [
    {'name': 'Bangle Box', 'variant': 'Ratu', 'unit': 'Medium', 'qty': 25},
  ],
  'note': null,
};

void main() {
  group('ActivityEvent', () {
    test('a karigar IN carries the entry and its karigar', () {
      final e = ActivityEvent.fromJson(receipt());
      expect(e.id, 4);
      expect(e.partyId, 7);
      expect(e.isKarigarEntry, isTrue);
    });

    test('an OUT is a karigar entry too; a payment is not', () {
      expect(
        ActivityEvent.fromJson({...receipt(), 'kind': 'issue'}).isKarigarEntry,
        isTrue,
      );
      expect(
        ActivityEvent.fromJson({
          ...receipt(),
          'kind': 'payment',
          'amount': 500,
          'lines': [],
        }).isKarigarEntry,
        isFalse,
      );
    });

    // A server deployed before party_id still sends a feed the dashboard reads;
    // it only cannot offer Delete.
    test('decodes without party_id', () {
      final e = ActivityEvent.fromJson(receipt()..remove('party_id'));
      expect(e.partyId, isNull);
      expect(e.lines.single.qty, 25);
    });
  });
}
