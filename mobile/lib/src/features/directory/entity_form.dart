import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/api_exception.dart';
import '../../format.dart' as fmt;
import '../../models/directory.dart';
import '../../theme.dart';
import '../auth/auth_controller.dart';

/// What the four kinds of record have in common, and where they differ.
///
/// Vendors, karigars, materials and products are four routes with the same
/// three verbs, so they get one form. The fields differ, and so does the noun in
/// every message, and that is what this carries.
enum EntityKind {
  vendor('vendor', 'Vendor', '/vendors'),
  karigar('karigar', 'Karigar', '/karigars'),
  // "Material" on screen and `items` on the wire. The shop says material; the
  // schema said items first and renaming a table is not worth the migration.
  item('item', 'Material', '/items'),
  product('product', 'Product', '/products');

  const EntityKind(this.wire, this.label, this.path);

  final String wire;
  final String label;
  final String path;

  bool get isCatalogue => this == item || this == product;
}

/// How the form was left. Removal is told apart from a save because a removed
/// record is only hidden — `GET /:id` still answers for it — so the page behind
/// cannot find out by reloading.
enum FormOutcome { saved, removed }

/// Adding or editing one record.
///
/// Only the fields the website's own form has. A phone form that collects more
/// than the desk one produces records the desk cannot edit; one that collects
/// less produces records that look half-entered there.
///
/// Vendors and karigars are a plain form. Materials and products are the
/// website's catalogue sheet: a name, and one line per size and design with how
/// many are on hand — the same `/catalogue` routes the website saves through.
class EntityForm extends ConsumerStatefulWidget {
  const EntityForm({
    super.key,
    required this.kind,
    this.existing,
    this.catalogue,
  });

  final EntityKind kind;

  /// A vendor or karigar being edited, straight from `GET /<path>/:id`.
  final Map<String, dynamic>? existing;

  /// A material or product being edited, as the catalogue list returns it.
  final CatalogueRow? catalogue;

  @override
  ConsumerState<EntityForm> createState() => _EntityFormState();
}

class _EntityFormState extends ConsumerState<EntityForm> {
  final _form = GlobalKey<FormState>();

  late final _name = TextEditingController(
    text: widget.catalogue?.name ?? _raw('name'),
  );
  late final _phone = TextEditingController(text: _raw('phone'));
  late final _city = TextEditingController(text: _raw('city'));
  late final _address = TextEditingController(text: _raw('address'));
  late final _gst = TextEditingController(text: _raw('gst_no'));
  late final _notes = TextEditingController(text: _raw('notes'));
  late final _opening = TextEditingController(text: _openingText());

  /// The sheet, for a material or product. Starts with one blank line when
  /// adding, so the first thing typed after the name has somewhere to go.
  late final List<_LineControllers> _lines = [
    for (final l in widget.catalogue?.lines ?? const <SheetLine>[])
      _LineControllers.from(l),
    if (widget.catalogue == null) _LineControllers.blank(),
  ];

  bool _saving = false;

  bool get _isEdit => widget.existing != null || widget.catalogue != null;
  EntityKind get _kind => widget.kind;

  String _raw(String key) {
    final v = widget.existing?[key];
    return v == null ? '' : '$v';
  }

  /// Blank rather than "0" when there is none, the way the website shows it.
  String _openingText() {
    final v = num.tryParse(_raw('opening_balance')) ?? 0;
    return v == 0 ? '' : fmt.qty(v.toDouble()).replaceAll(',', '');
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _city, _address, _gst, _notes, _opening]) {
      c.dispose();
    }
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  String? _clean(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  List<Map<String, dynamic>> _sheetLines() => [
    for (final l in _lines)
      if (!l.isBlank) l.toJson(),
  ];

  /// Where the save goes and what it carries.
  (String method, String path, Map<String, dynamic> body) _request() {
    final name = _name.text.trim();
    switch (_kind) {
      case EntityKind.vendor:
        return (
          _isEdit ? 'PUT' : 'POST',
          _isEdit ? '/vendors/${widget.existing!['id']}' : '/vendors',
          {
            'name': name,
            'phone': _clean(_phone),
            'city': _clean(_city),
            'address': _clean(_address),
            'gst_no': _clean(_gst),
            'notes': _clean(_notes),
            // Sent on every save, edit included. The route defaults a missing
            // one to 0 and the update writes it, so leaving it out of an edit
            // quietly wiped the khata's starting point.
            'opening_balance': double.tryParse(_opening.text.trim()) ?? 0,
          },
        );
      case EntityKind.karigar:
        return (
          _isEdit ? 'PUT' : 'POST',
          _isEdit ? '/karigars/${widget.existing!['id']}' : '/karigars',
          {
            'name': name,
            'phone': _clean(_phone),
            // Not asked for on the phone — the website's form has no such
            // field — but an edit is a whole-record PUT, so what is already
            // stored has to travel back or it is replaced with nothing.
            'product_types': widget.existing?['product_types'] ?? const [],
            'notes': _clean(_notes),
          },
        );
      case EntityKind.item:
      case EntityKind.product:
        final lines = _sheetLines();
        if (_isEdit) {
          return (
            'PUT',
            '/catalogue/${_kind.wire}/${widget.catalogue!.id}/sheet',
            {'name': name, 'lines': lines},
          );
        }
        return (
          'POST',
          '/catalogue/bulk',
          {
            'kind': _kind.wire,
            // One line is how a record with no size or design yet is made.
            'lines': lines.isEmpty
                ? [
                    {'name': name},
                  ]
                : [
                    for (final l in lines) {'name': name, ...l},
                  ],
          },
        );
    }
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;

    setState(() => _saving = true);
    final api = ref.read(apiClientProvider);
    final (method, path, body) = _request();
    try {
      if (method == 'PUT') {
        await api.put(path, body: body);
      } else {
        await api.post(path, body: body);
      }
      if (!mounted) return;
      Navigator.of(context).pop(FormOutcome.saved);
    } on ApiException catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final name = _name.text.trim();
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Remove $name?'),
        content: Text(
          'It stops appearing in lists and pickers. Everything already recorded '
          'against this ${_kind.label.toLowerCase()} stays exactly as it is.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.warnColor,
              // Without this the label keeps the theme's onPrimary — dark blue
              // on the warning orange, which is the one button on screen that
              // has to be read before it is pressed.
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (sure != true) return;

    final id = widget.catalogue?.id ?? widget.existing!['id'];
    setState(() => _saving = true);
    try {
      await ref.read(apiClientProvider).delete('${_kind.path}/$id');
      if (!mounted) return;
      Navigator.of(context).pop(FormOutcome.removed);
    } on ApiException catch (e) {
      // A material still holding stock is refused with the reason ("Still
      // holding 20 meter…"), which is exactly what the owner needs to read.
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit ${_kind.label}' : 'New ${_kind.label}'),
        actions: [
          if (_isEdit)
            IconButton(
              onPressed: _saving ? null : _delete,
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: 'Remove',
            ),
        ],
      ),
      // The button lives in the body, not in `bottomNavigationBar`. A Scaffold
      // resizes its body for the keyboard but pushes the bottom bar off the
      // screen, so Save was invisible for exactly as long as anyone was filling
      // the form in. Here it rides up and sits on top of the keyboard.
      body: Column(
        children: [
          Expanded(
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(AppTheme.gap * 2),
                children: [
                  _Box(
                    controller: _name,
                    label: '${_kind.label} name',
                    autofocus: !_isEdit,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'A name is what everything else hangs off'
                        : null,
                  ),

                  if (!_kind.isCatalogue)
                    _Box(
                      controller: _phone,
                      label: 'Phone',
                      keyboardType: TextInputType.phone,
                    ),

                  if (_kind == EntityKind.vendor) ...[
                    _Box(controller: _city, label: 'City'),
                    _Box(controller: _address, label: 'Address', lines: 2),
                    _Box(controller: _gst, label: 'GST number'),
                    _Box(
                      controller: _opening,
                      label: 'Opening balance (₹)',
                      hint: 'What was already owed before this app',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      formatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]')),
                      ],
                    ),
                  ],

                  if (_kind.isCatalogue) ..._sheet(context),

                  if (!_kind.isCatalogue)
                    _Box(controller: _notes, label: 'Notes', lines: 3),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(AppTheme.gap * 2),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    disabledBackgroundColor: scheme.outlineVariant,
                  ),
                  child: _saving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(_isEdit ? 'Save changes' : 'Add ${_kind.label}'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The size / design / qty lines, as the website's sheet has them.
  List<Widget> _sheet(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isItem = _kind == EntityKind.item;

    return [
      Padding(
        padding: const EdgeInsets.only(
          left: AppTheme.gap * 0.5,
          bottom: AppTheme.gap,
        ),
        child: Text(
          _isEdit
              ? 'STOCK — change a quantity to correct it'
              : 'STOCK — leave quantity blank if none in hand',
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
            letterSpacing: 1.0,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      for (var i = 0; i < _lines.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: AppTheme.gap * 1.5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 4,
                child: _cell(_lines[i].size, isItem ? 'Unit' : 'Size'),
              ),
              const SizedBox(width: AppTheme.gap),
              Expanded(
                flex: 4,
                child: _cell(_lines[i].design, isItem ? 'Colour' : 'Design'),
              ),
              const SizedBox(width: AppTheme.gap),
              Expanded(
                flex: 3,
                child: _cell(
                  _lines[i].qty,
                  'Qty',
                  keyboardType: TextInputType.numberWithOptions(
                    decimal: true,
                    // Editing may hand back an oversold (negative) bucket.
                    signed: _isEdit,
                  ),
                  formatters: [
                    FilteringTextInputFormatter.allow(
                      _isEdit ? RegExp(r'[0-9.\-]') : RegExp(r'[0-9.]'),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _removeLine(i),
                icon: const Icon(Icons.close_rounded, size: 18),
                tooltip: 'Remove line',
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() => _lines.add(_LineControllers.blank())),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add line'),
        ),
      ),
    ];
  }

  /// Strike a line off the sheet — asking first when it holds stock.
  ///
  /// On save the server does not delete that bucket: it books an adjustment
  /// bringing it to zero, and whatever put the stock there (a karigar IN, a
  /// purchase) stays exactly where it was. Owners reached for ✕ to undo a wrong
  /// IN and got an "Adjusted −25" beside an entry that was still there. The
  /// way to take an entry back is to delete the entry, so say so here.
  Future<void> _removeLine(int i) async {
    final line = _lines[i];
    final held = line.original?.qty ?? 0;
    if (_isEdit && held != 0) {
      final label = [
        line.original?.size,
        line.original?.design,
      ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
      final unit = _kind == EntityKind.product ? ' pcs' : '';
      final sure = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Set ${label.isEmpty ? 'this line' : label} to 0?'),
          content: Text(
            'Saving books an adjustment of ${fmt.qty(-held)}$unit so this '
            'stock reads 0. The entries that brought it in stay as they are.\n\n'
            'To take back a wrong IN or OUT, open it from the dashboard and '
            'delete the entry instead.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Keep line'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.warnColor,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Set to 0'),
            ),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }
    setState(() => _lines.removeAt(i).dispose());
  }

  Widget _cell(
    TextEditingController c,
    String label, {
    TextInputType? keyboardType,
    List<TextInputFormatter>? formatters,
  }) => TextField(
    controller: c,
    keyboardType: keyboardType,
    inputFormatters: formatters,
    textCapitalization: TextCapitalization.words,
    decoration: InputDecoration(labelText: label, isDense: true),
  );
}

/// One sheet line's three boxes.
class _LineControllers {
  _LineControllers(this.size, this.design, this.qty, [this.original]);

  factory _LineControllers.blank() => _LineControllers(
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
  );

  factory _LineControllers.from(SheetLine l) => _LineControllers(
    TextEditingController(text: l.size ?? ''),
    TextEditingController(text: l.design ?? ''),
    TextEditingController(
      text: l.qty == null ? '' : fmt.qty(l.qty!).replaceAll(',', ''),
    ),
    l,
  );

  /// The bucket as the server holds it, for a line that came from the record.
  /// Null for a line added on this screen.
  final SheetLine? original;

  final TextEditingController size;
  final TextEditingController design;
  final TextEditingController qty;

  bool get isBlank =>
      size.text.trim().isEmpty &&
      design.text.trim().isEmpty &&
      qty.text.trim().isEmpty;

  Map<String, dynamic> toJson() {
    String? clean(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    return SheetLine(
      size: clean(size),
      design: clean(design),
      qty: double.tryParse(qty.text.trim()),
    ).toJson();
  }

  void dispose() {
    size.dispose();
    design.dispose();
    qty.dispose();
  }
}

class _Box extends StatelessWidget {
  const _Box({
    required this.controller,
    required this.label,
    this.hint,
    this.lines = 1,
    this.autofocus = false,
    this.keyboardType,
    this.formatters,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final int lines;
  final bool autofocus;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? formatters;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppTheme.gap * 2),
    child: TextFormField(
      controller: controller,
      autofocus: autofocus,
      maxLines: lines,
      keyboardType: keyboardType,
      inputFormatters: formatters,
      validator: validator,
      textCapitalization: TextCapitalization.words,
      decoration: InputDecoration(labelText: label, hintText: hint),
    ),
  );
}
