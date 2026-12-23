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

  @override
  Widget build(BuildContext context) => LivePage(
    title: 'Stock',
    action: store.isOwner
        ? FloatingActionButton.extended(
            heroTag: 'product',
            onPressed: () => openPage<void>(context, const NewProductPage()),
            icon: const Icon(Icons.add),
            label: const Text('New product'),
          )
        : null,
    builder: (context) {
      final String q = _search.text.toLowerCase();
      final List<Product> list = store.products
          .where((p) => '${p.name} ${p.code}'.toLowerCase().contains(q))
          .where(
            (p) =>
                _filter == 'All' ||
                (_filter == 'Low stock' && p.isLow) ||
                (_filter == 'Combos' && p.isCombo) ||
                _filter == p.type ||
                _filter == p.category,
          )
          .toList();
      return [
        SearchBox(_search, () => setState(() {})),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Choice(
            options: [
              'All',
              'Low stock',
              'Combos',
              ...itemTypes,
              ...categories.where((c) => c != 'Set'),
            ],
            value: _filter,
            onPick: (f) => setState(() => _filter = f),
          ),
        ),
        if (list.isEmpty) const EmptyNote('No product matches.'),
        for (final Product p in list) ProductCard(p),
      ];
    },
  );
}

class ProductCard extends StatelessWidget {
  const ProductCard(this.product, {super.key});
  final Product product;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      leading: ProductPicture(product),
      title: Text(product.name),
      subtitle: Text('${product.code}  •  ${rupees(product.price)}'),
      trailing: Tag(
        '${product.stock} left',
        product.isLow ? badColor : goodColor,
      ),
      onTap: () => openPage<void>(context, ProductPage(product)),
    ),
  );
}

class ProductPage extends StatelessWidget {
  const ProductPage(this.product, {super.key});
  final Product product;

  @override
  Widget build(BuildContext context) => LivePage(
    title: product.name,
    builder: (context) => [
      ValueRow('Code', product.code),
      ValueRow('Category', product.category),
      ValueRow('Type', product.type),
      ValueRow('Selling price', rupees(product.price)),
      if (store.isOwner) ...[
        ValueRow('Cost', rupees(product.unitCost)),
        ValueRow('Profit per piece', rupees(product.price - product.unitCost)),
      ],
      ValueRow('Low-stock alert at', '${product.lowLimit}'),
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
        for (final Variant v in product.variants)
          Row(
            children: [
              Expanded(child: ValueRow(v.name, '${v.stock}')),
              if (store.isOwner)
                TextButton(
                  onPressed: () => _correct(context, v),
                  child: const Text('Correct'),
                ),
            ],
          ),
      ],
    ],
  );

  Future<void> _correct(BuildContext context, Variant v) async {
    final TextEditingController count = TextEditingController(
      text: '${v.stock}',
    );
    String reason = adjustReasons.first;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Correct stock'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Field('Pieces you have now', count, number: true),
              const Text('Reason'),
              Choice(
                options: adjustReasons,
                value: reason,
                onPick: (r) => setLocal(() => reason = r),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Go back'),
            ),
            FilledButton(
              onPressed: () {
                if (count.text.trim().isNotEmpty) Navigator.pop(context, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok ?? false) {
      store.adjustStock(product, v, numberOf(count) - v.stock, reason);
    }
  }
}

class _VariantInput {
  final TextEditingController name = TextEditingController();
  final TextEditingController stock = TextEditingController();
}

class NewProductPage extends StatefulWidget {
  const NewProductPage({super.key});

  @override
  State<NewProductPage> createState() => _NewProductPageState();
}

class _NewProductPageState extends State<NewProductPage> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _code = TextEditingController();
  final TextEditingController _cost = TextEditingController();
  final TextEditingController _price = TextEditingController();
  final TextEditingController _low = TextEditingController(text: '2');
  final List<_VariantInput> _variants = [_VariantInput()];
  final List<ComboPart> _parts = [];
  bool _combo = false;
  String _category = categories.first;
  String _type = itemTypes.first;

  void _save() {
    if (_name.text.trim().isEmpty || numberOf(_price) == 0) {
      showNote(context, 'Add a name and selling price');
      return;
    }
    if (_combo && _parts.fold<int>(0, (s, c) => s + c.qty) < 2) {
      showNote(context, 'Add at least 2 pieces to the combo');
      return;
    }
    final String code = _code.text.trim();
    store.products.add(
      Product(
        name: _name.text.trim(),
        code: code.isEmpty ? 'P-${store.products.length + 1}' : code,
        category: _combo ? 'Set' : _category,
        type: _type,
        price: numberOf(_price),
        cost: _combo ? 0 : numberOf(_cost).toDouble(),
        lowLimit: numberOf(_low),
        parts: _combo ? List<ComboPart>.of(_parts) : null,
        variants: _combo
            ? null
            : [
                for (final _VariantInput v in _variants)
                  Variant(
                    v.name.text.trim().isEmpty
                        ? 'Standard'
                        : v.name.text.trim(),
                    numberOf(v.stock),
                  ),
              ],
      ),
    );
    store.changed();
    Navigator.pop(context);
  }

  Future<void> _addPart() async {
    final PickedItem? picked = await pickItem(
      context,
      allowCombos: false,
      needStock: false,
    );
    final Variant? v = picked?.variant;
    if (picked == null || v == null || !mounted) return;
    setState(() {
      final int i = _parts.indexWhere((c) => c.variant == v);
      if (i < 0) {
        _parts.add(ComboPart(picked.product, v, 1));
      } else {
        _parts[i] = ComboPart(picked.product, v, _parts[i].qty + 1);
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('New product')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('This is a combo or set'),
            subtitle: const Text('Made from products already in stock'),
            value: _combo,
            onChanged: (v) => setState(() => _combo = v),
          ),
          Field('Name', _name),
          Field('Item code (optional)', _code),
          if (!_combo) ...[
            const Heading('Category'),
            Choice(
              options: categories.where((c) => c != 'Set').toList(),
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
          if (!_combo) Field('Cost price', _cost, money: true),
          Field('Selling price', _price, money: true),
          Field('Low-stock alert at', _low, number: true),
          if (_combo) ...[
            const Heading('Pieces in this set'),
            for (final ComboPart c in _parts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${c.product.name} (${c.variant.name}) x${c.qty}'),
                trailing: IconButton(
                  tooltip: 'Remove',
                  onPressed: () => setState(() => _parts.remove(c)),
                  icon: const Icon(Icons.close),
                ),
              ),
            OutlinedButton(onPressed: _addPart, child: const Text('Add piece')),
          ] else ...[
            const Heading('Colours or sizes'),
            for (final _VariantInput v in _variants)
              Row(
                children: [
                  Expanded(flex: 2, child: Field('Colour or size', v.name)),
                  const SizedBox(width: 8),
                  Expanded(child: Field('Stock', v.stock, number: true)),
                ],
              ),
            OutlinedButton(
              onPressed: () => setState(() => _variants.add(_VariantInput())),
              child: const Text('Add another colour or size'),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(onPressed: _save, child: const Text('Save product')),
        ],
      ),
    ),
  );
}
