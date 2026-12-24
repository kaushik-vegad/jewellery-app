import 'package:flutter/material.dart';

import 'data.dart';
import 'widgets.dart';

class StockTab extends StatefulWidget {
  const StockTab({super.key});

  @override
  State<StockTab> createState() => _StockTabState();
}

class _StockTabState extends State<StockTab> {
  final TextEditingController _search = TextEditingController();
  String _filter = 'All';

  bool _show(Product p) =>
      _filter == 'All' ||
      (_filter == 'Low stock' && p.isLow) ||
      _filter == p.type ||
      _filter == p.category;

  @override
  Widget build(BuildContext context) => LivePage(
    title: 'Stock',
    action: store.isOwner
        ? FloatingActionButton.extended(
            heroTag: 'product',
            onPressed: () => openPage<void>(context, const ProductFormPage()),
            icon: const Icon(Icons.add),
            label: const Text('Add product'),
          )
        : null,
    builder: (context) {
      final List<Product> list = store
          .search(_search.text)
          .where(_show)
          .toList();
      return [
        SearchBox(_search, () => setState(() {})),
        Choice(
          oneLine: true,
          options: ['All', 'Low stock', ...itemTypes, ...store.usedCategories],
          value: _filter,
          onPick: (f) => setState(() => _filter = f),
        ),
        if (list.isEmpty)
          EmptyNote(
            store.products.isEmpty
                ? 'No products yet. Add one, or add a purchase.'
                : 'No product matches.',
          ),
        ...grouped<Product>(list, (p) => p.category, ProductCard.new),
      ];
    },
  );
}

class ProductCard extends StatelessWidget {
  const ProductCard(this.product, {super.key});
  final Product product;

  @override
  Widget build(BuildContext context) => PictureCard(
    picture: Picture.of(product),
    title: product.name,
    lines: [
      '${product.code}, ${rupees(product.price)}',
      if (product.purchaseCodes.isNotEmpty)
        'Purchase code ${product.purchaseCodes.join(', ')}',
    ],
    trailing: Tag('${product.stock} left', product.isLow ? badColor : goodColor),
    onTap: () => openPage<void>(context, ProductPage(product)),
  );
}

class ProductPage extends StatelessWidget {
  const ProductPage(this.product, {super.key});
  final Product product;

  @override
  Widget build(BuildContext context) => LivePage(
    title: product.name,
    builder: (context) {
      final double? cost = product.unitCost;
      final List<(Purchase, PurchaseLine)> history = store.historyOf(product);
      return [
        Align(
          alignment: Alignment.centerLeft,
          child: Picture.of(product, size: product.photo.isEmpty ? 72 : 200),
        ),
        const SizedBox(height: 8),
        ValueRow('Item code', product.code),
        if (product.purchaseCodes.isNotEmpty)
          ValueRow('Purchase code', product.purchaseCodes.join(', ')),
        ValueRow('Category', product.category),
        ValueRow('Type', product.type),
        ValueRow('Selling price', rupees(product.price)),
        if (store.isOwner && cost != null) ...[
          ValueRow('Cost', rupees(cost)),
          ValueRow('Profit per piece', rupees(product.price - cost)),
        ],
        ValueRow('Low-stock alert at', '${product.lowLimit}'),
        if (store.isOwner) ...[
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () =>
                openPage<void>(context, ProductFormPage(old: product)),
            child: const Text('Edit product'),
          ),
        ],
        if (product.isCombo) ...[
          const Heading('Pieces in this set'),
          for (final ComboPart c in product.parts)
            ValueRow(
              '${c.product.name} (${c.variant.name}) x${c.qty}',
              '${c.variant.stock} in stock',
            ),
          ValueRow('Full sets available', '${product.stock}', strong: true),
        ] else ...[
          const Heading('Stock by colour or size'),
          for (int i = 0; i < product.variants.length; i++)
            PictureCard(
              title: product.variants[i].name,
              lines: [
                'Code ${product.codeOf(i)}, ${product.variants[i].stock} in stock',
              ],
              trailing: store.isOwner
                  ? TextButton(
                      onPressed: () => _correct(context, i),
                      child: const Text('Correct'),
                    )
                  : null,
            ),
        ],
        if (store.isOwner && history.isNotEmpty) ...[
          const Heading('Purchase history'),
          for (final (Purchase b, PurchaseLine l) in history)
            PictureCard(
              title: l.code.isEmpty ? 'No purchase code' : l.code,
              lines: [
                '${b.supplier.name}, ${dateText(b.date)}'
                    '${b.bill.isEmpty ? '' : ', bill ${b.bill}'}',
                '${l.title}, ${l.qty} x ${rupees(l.unitCost)}',
              ],
            ),
        ],
      ];
    },
  );

  Future<void> _correct(BuildContext context, int i) async {
    final (int, String)? a = await askNumber(
      context,
      'Correct stock',
      'Pieces you have now',
      product.variantAt(i).stock,
      options: adjustReasons,
      money: false,
    );
    if (a == null || !context.mounted) return;
    await save(
      context,
      () => store.correctStock(product, i, a.$1, a.$2),
      done: 'Stock corrected',
    );
  }
}

class PickedItem {
  const PickedItem(this.product, this.variant, {this.variantName = ''});
  final Product product;

  /// Null for a combo, or for a new colour or size named [variantName].
  final int? variant;
  final String variantName;

  OrderLine toLine(int qty, {bool isReplacement = false}) => OrderLine(
    product: product,
    variant: variant,
    qty: qty,
    price: product.price,
    isReplacement: isReplacement,
  );
}

/// Choosing an item. For a purchase, items with no stock can be chosen too,
/// and a new colour or size can be added.
class PickItemPage extends StatefulWidget {
  const PickItemPage({
    super.key,
    this.allowCombos = true,
    this.needStock = true,
    this.allowNewVariant = false,
  });
  final bool allowCombos;
  final bool needStock;
  final bool allowNewVariant;

  @override
  State<PickItemPage> createState() => _PickItemPageState();
}

class _PickItemPageState extends State<PickItemPage> {
  final TextEditingController _search = TextEditingController();
  String _category = 'All';

  @override
  Widget build(BuildContext context) => LivePage(
    title: 'Pick an item',
    builder: (context) {
      final List<Product> list = store
          .search(_search.text)
          .where((p) => widget.allowCombos || !p.isCombo)
          .where((p) => _category == 'All' || p.category == _category)
          .toList();
      return [
        SearchBox(_search, () => setState(() {})),
        Choice(
          oneLine: true,
          options: [
            'All',
            ...store.usedCategories.where(
              (c) => widget.allowCombos || c != setCategory,
            ),
          ],
          value: _category,
          onPick: (c) => setState(() => _category = c),
        ),
        if (list.isEmpty) const EmptyNote('No item matches.'),
        ...grouped<Product>(list, (p) => p.category, _tile),
      ];
    },
  );

  Widget _tile(Product p) {
    void pick(PickedItem item) => Navigator.pop(context, item);
    bool can(int stock) => !widget.needStock || stock > 0;
    return PictureCard(
      picture: Picture.of(p),
      title: p.name,
      lines: [
        [
          p.code,
          rupees(p.price),
          if (p.purchaseCodes.isNotEmpty)
            'purchase code ${p.purchaseCodes.join(', ')}',
        ].join(', '),
      ],
      below: Wrap(
        spacing: 8,
        children: [
          if (p.isCombo)
            ActionChip(
              label: Text('Add set (${p.stock} left)'),
              onPressed: can(p.stock) ? () => pick(PickedItem(p, null)) : null,
            )
          else
            for (int i = 0; i < p.variants.length; i++)
              ActionChip(
                label: Text('${p.variants[i].name} (${p.variants[i].stock} left)'),
                onPressed: can(p.variants[i].stock)
                    ? () => pick(PickedItem(p, i))
                    : null,
              ),
          if (widget.allowNewVariant)
            ActionChip(
              label: const Text('+ New colour or size'),
              onPressed: () async {
                final String? name = await askText(
                  context,
                  p.name,
                  'New colour or size',
                );
                if (name != null && mounted) {
                  pick(PickedItem(p, null, variantName: name));
                }
              },
            ),
        ],
      ),
    );
  }
}

/// Text boxes for one colour or size and its pieces.
class VariantInput {
  final TextEditingController name = TextEditingController();
  final TextEditingController pieces = TextEditingController();

  Variant toVariant() => Variant(
    name.text.trim().isEmpty ? 'Standard' : name.text.trim(),
    numberOf(pieces),
  );
}

/// '' or a problem, such as the same colour typed twice.
String variantProblem(List<Variant> list) {
  final Set<String> names = {for (final Variant v in list) v.name.toLowerCase()};
  return names.length == list.length
      ? ''
      : 'Give each colour or size a different name';
}

class VariantFields extends StatelessWidget {
  const VariantFields(this.list, {super.key, required this.onAdd, this.pieces = 'Pieces'});
  final List<VariantInput> list;
  final VoidCallback onAdd;
  final String pieces;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final VariantInput v in list)
        Row(
          spacing: 8,
          children: [
            Expanded(flex: 3, child: Field('Colour or size', v.name)),
            Expanded(flex: 2, child: Field(pieces, v.pieces, number: true)),
          ],
        ),
      OutlinedButton(
        onPressed: onAdd,
        child: const Text('+ Another colour or size'),
      ),
    ],
  );
}

/// Adds a product, or edits [old].
class ProductFormPage extends StatefulWidget {
  const ProductFormPage({super.key, this.old});
  final Product? old;

  @override
  State<ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends State<ProductFormPage> {
  Product? get _old => widget.old;
  late final TextEditingController _name = TextEditingController(
    text: _old?.name,
  );
  late final TextEditingController _code = TextEditingController(
    text: _old?.code,
  );
  late final TextEditingController _price = TextEditingController(
    text: _old == null ? '' : '${_old!.price}',
  );
  late final TextEditingController _low = TextEditingController(
    text: '${_old?.lowLimit ?? 2}',
  );
  final TextEditingController _cost = TextEditingController();
  final TextEditingController _purchaseCode = TextEditingController();
  final List<VariantInput> _variants = [VariantInput()];
  final List<ComboPart> _parts = [];
  late bool _combo = _old?.isCombo ?? false;
  late String _category = _old?.category ?? store.categoryNames.first;
  late String _type = _old?.type ?? itemTypes.first;
  late String _photo = _old?.photo ?? '';

  Future<void> _addPart() async {
    final PickedItem? picked = await openPage<PickedItem>(
      context,
      const PickItemPage(allowCombos: false, needStock: false),
    );
    final int? v = picked?.variant;
    if (picked == null || v == null || !mounted) return;
    setState(() {
      final int i = _parts.indexWhere(
        (c) => c.product == picked.product && c.index == v,
      );
      if (i < 0) {
        _parts.add(ComboPart(picked.product, v, 1));
      } else {
        _parts[i] = ComboPart(picked.product, v, _parts[i].qty + 1);
      }
    });
  }

  void _save() {
    final bool isNew = _old == null;
    final List<Variant> variants = [
      for (final VariantInput v in _variants) v.toVariant(),
    ];
    if (isNew && _combo && _parts.fold<int>(0, (s, c) => s + c.qty) < 2) {
      showNote(context, 'Add at least 2 pieces to the set');
      return;
    }
    final String problem = isNew && !_combo ? variantProblem(variants) : '';
    if (problem.isNotEmpty) {
      showNote(context, problem);
      return;
    }
    saveAndClose(
      context,
      () => store.saveProduct(
        old: _old,
        name: _name.text,
        code: _code.text,
        category: _combo ? setCategory : _category,
        type: _type,
        price: numberOf(_price),
        cost: numberOf(_cost),
        lowLimit: numberOf(_low),
        purchaseCode: _purchaseCode.text,
        photo: _photo,
        variants: _combo ? const [] : variants,
        parts: _combo ? _parts : const [],
      ),
      done: 'Product saved',
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isNew = _old == null;
    return FormPage(
      title: isNew ? 'New product' : 'Edit product',
      saveLabel: 'Save product',
      onSave: _save,
      children: [
        PhotoButton(
          category: _combo ? setCategory : _category,
          photo: _photo,
          onPhoto: (p) {
            if (mounted) setState(() => _photo = p);
          },
        ),
        if (isNew)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('This is a combo or set'),
            subtitle: const Text('Made from products already in stock'),
            value: _combo,
            onChanged: (v) => setState(() => _combo = v),
          ),
        Field('Name', _name),
        Field(
          isNew
              ? 'Item code (empty: ${store.newCode(_combo ? setCategory : _category)})'
              : 'Item code',
          _code,
        ),
        Field(
          isNew ? 'Purchase code (optional)' : 'Add a purchase code (optional)',
          _purchaseCode,
        ),
        if (!_combo) ...[
          const Heading('Category'),
          CategoryChoice(
            value: _category,
            onPick: (c) => setState(() => _category = c),
          ),
        ],
        const Heading('Type'),
        Choice(
          options: itemTypes,
          value: _type,
          onPick: (t) => setState(() => _type = t),
        ),
        const SizedBox(height: 8),
        if (isNew && !_combo) Field('Cost price', _cost, money: true),
        Field('Selling price', _price, money: true),
        Field('Low-stock alert at', _low, number: true),
        if (isNew && _combo) ...[
          const Heading('Pieces in this set'),
          for (final ComboPart c in _parts)
            PictureCard(
              picture: Picture.of(c.product),
              title: c.product.name,
              lines: ['${c.variant.name} x${c.qty}'],
              trailing: IconButton(
                tooltip: 'Remove',
                onPressed: () => setState(() => _parts.remove(c)),
                icon: const Icon(Icons.close),
              ),
            ),
          OutlinedButton(onPressed: _addPart, child: const Text('+ Add piece')),
        ],
        if (isNew && !_combo) ...[
          const Heading('Colours or sizes in stock now'),
          VariantFields(
            _variants,
            onAdd: () => setState(() => _variants.add(VariantInput())),
          ),
        ],
      ],
    );
  }
}
