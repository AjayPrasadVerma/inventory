// What the entry form will let through. A line with no size on an item that
// has sizes is filed by the server under "pcs" (material) or no variant
// (product): a second bucket nobody meant, so the form refuses it.
import 'package:acronix_inventory/src/features/entry/entry_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EntryDraft', () {
    test('an item with known sizes cannot be added without one', () {
      const draft = EntryDraft(item: 'Foam Sheet', itemSizes: ['sheet']);
      expect(draft.needsSize, isTrue);
      expect(draft.canAddLine, isFalse);
    });

    test('choosing the size lets the line through', () {
      const draft = EntryDraft(
        item: 'Foam Sheet',
        itemSizes: ['sheet'],
        size: 'sheet',
      );
      expect(draft.needsSize, isFalse);
      expect(draft.canAddLine, isTrue);
    });

    test('a new item with no sizes yet may still go blank', () {
      const draft = EntryDraft(item: 'Brand New Board');
      expect(draft.needsSize, isFalse);
      expect(draft.canAddLine, isTrue);
    });

    test('nothing can be added before an item is chosen', () {
      expect(const EntryDraft().canAddLine, isFalse);
    });
  });
}
