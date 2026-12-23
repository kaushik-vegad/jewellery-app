// Small building blocks used by every screen.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data.dart';

/// The one store the whole app uses.
final Store store = Store();

const Color goodColor = Color(0xFF1E6B4A);
const Color warnColor = Color(0xFF9A5B00);
const Color badColor = Color(0xFFB3261E);

Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: (_) => page));

void showNote(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

int numberOf(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;

/// A page that redraws whenever stock, orders or payments change.
class LivePage extends StatelessWidget {
  const LivePage({
    super.key,
    required this.title,
    required this.builder,
    this.action,
  });

  final String title;
  final List<Widget> Function(BuildContext context) builder;
  final Widget? action;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: Text(title)),
      floatingActionButton: action,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: builder(context),
        ),
      ),
    ),
  );
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Text(text, textAlign: TextAlign.center),
  );
}

class Tag extends StatelessWidget {
  const Tag(this.text, this.color, {super.key});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: color,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

Color statusColor(String s) {
  switch (s) {
    case 'Delivered':
      return goodColor;
    case 'Cancelled':
    case 'Returned':
      return badColor;
    case 'New':
      return const Color(0xFF6B2148);
    default:
      return const Color(0xFF2F5597);
  }
}

Color payColor(ShopOrder o) {
  if (o.due > 0) return warnColor;
  if (o.due < 0) return badColor;
  return goodColor;
}

/// Label on the left, value on the right.
class ValueRow extends StatelessWidget {
  const ValueRow(this.label, this.value, {super.key, this.strong = false});
  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final TextStyle? style = strong
        ? Theme.of(context).textTheme.titleMedium
        : Theme.of(context).textTheme.bodyLarge;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(value, style: style, textAlign: TextAlign.right),
          ),
        ],
      ),
    );
  }
}

class Field extends StatelessWidget {
  const Field(
    this.label,
    this.controller, {
    super.key,
    this.number = false,
    this.money = false,
    this.onChanged,
    this.lines = 1,
  });

  final String label;
  final TextEditingController controller;
  final bool number;
  final bool money;
  final ValueChanged<String>? onChanged;
  final int lines;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: TextField(
      controller: controller,
      onChanged: onChanged,
      maxLines: lines,
      keyboardType: number || money ? TextInputType.number : null,
      textCapitalization: TextCapitalization.sentences,
      inputFormatters: number || money
          ? [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(8),
            ]
          : null,
      decoration: InputDecoration(
        labelText: label,
        prefixText: money ? '₹ ' : null,
      ),
    ),
  );
}

class SearchBox extends StatelessWidget {
  const SearchBox(this.controller, this.onChanged, {super.key});
  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TextField(
      controller: controller,
      decoration: const InputDecoration(
        labelText: 'Search name or code',
        prefixIcon: Icon(Icons.search),
      ),
      onChanged: (_) => onChanged(),
    ),
  );
}

class Choice extends StatelessWidget {
  const Choice({
    super.key,
    required this.options,
    required this.value,
    required this.onPick,
  });
  final List<String> options;
  final String value;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final String o in options)
        ChoiceChip(
          label: Text(o),
          selected: o == value,
          onSelected: (_) => onPick(o),
        ),
    ],
  );
}

class QtyStepper extends StatelessWidget {
  const QtyStepper({super.key, required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        tooltip: 'Less',
        onPressed: () => onChanged(value - 1),
        icon: const Icon(Icons.remove_circle_outline),
      ),
      Text('$value', style: Theme.of(context).textTheme.titleMedium),
      IconButton(
        tooltip: 'More',
        onPressed: () => onChanged(value + 1),
        icon: const Icon(Icons.add_circle_outline),
      ),
    ],
  );
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String text,
  String yes,
) async {
  final bool? ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(text),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Go back'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return ok ?? false;
}

class PaymentEntry {
  const PaymentEntry(this.method, this.amount);
  final String method;
  final int amount;
}

/// Asks for an amount and, if [methods] is given, how it was paid.
Future<PaymentEntry?> askPayment(
  BuildContext context,
  String title,
  int suggested, {
  List<String> methods = payMethods,
}) {
  final TextEditingController amount = TextEditingController(
    text: '$suggested',
  );
  String method = methods.isEmpty ? '' : methods.first;
  return showDialog<PaymentEntry>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: Text(title),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Field('Amount', amount, money: true),
            if (methods.isNotEmpty)
              Choice(
                options: methods,
                value: method,
                onPick: (m) => setLocal(() => method = m),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Go back'),
          ),
          FilledButton(
            onPressed: () {
              final int value = numberOf(amount);
              if (value > 0) {
                Navigator.pop(context, PaymentEntry(method, value));
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

/// Coloured letters stand in for product photos until photos are added.
class ProductPicture extends StatelessWidget {
  const ProductPicture(this.product, {super.key});
  final Product product;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Container(
      width: 48,
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        product.name.substring(0, 1).toUpperCase(),
        style: Theme.of(
          context,
        ).textTheme.titleLarge?.copyWith(color: colors.onPrimaryContainer),
      ),
    );
  }
}

class PickedItem {
  const PickedItem(this.product, this.variant);
  final Product product;
  final Variant? variant;

  OrderLine toLine(int qty, {bool isReplacement = false}) => OrderLine(
    product: product,
    variant: variant,
    qty: qty,
    price: product.price,
    cost: product.unitCost,
    isReplacement: isReplacement,
  );
}

Future<PickedItem?> pickItem(
  BuildContext context, {
  bool allowCombos = true,
  bool needStock = true,
}) => openPage<PickedItem>(
  context,
  PickItemPage(allowCombos: allowCombos, needStock: needStock),
);

class PickItemPage extends StatefulWidget {
  const PickItemPage({
    super.key,
    required this.allowCombos,
    required this.needStock,
  });
  final bool allowCombos;
  final bool needStock;

  @override
  State<PickItemPage> createState() => _PickItemPageState();
}

class _PickItemPageState extends State<PickItemPage> {
  final TextEditingController _search = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final String q = _search.text.toLowerCase();
    final List<Product> list = store.products
        .where((p) => widget.allowCombos || !p.isCombo)
        .where((p) => '${p.name} ${p.code}'.toLowerCase().contains(q))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Pick an item')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SearchBox(_search, () => setState(() {})),
            if (list.isEmpty) const EmptyNote('No item matches this search.'),
            for (final Product p in list) _tile(context, p),
          ],
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, Product p) {
    void pick(Variant? v) => Navigator.pop(context, PickedItem(p, v));
    bool can(int stock) => !widget.needStock || stock > 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProductPicture(p),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name, style: Theme.of(context).textTheme.titleMedium),
                  Text('${p.code}  •  ${rupees(p.price)}'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (p.isCombo)
                        ActionChip(
                          label: Text('Add set (${p.stock} left)'),
                          onPressed: can(p.stock) ? () => pick(null) : null,
                        )
                      else
                        for (final Variant v in p.variants)
                          ActionChip(
                            label: Text('${v.name} (${v.stock} left)'),
                            onPressed: can(v.stock) ? () => pick(v) : null,
                          ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<Customer?> pickCustomer(BuildContext context) =>
    showModalBottomSheet<Customer>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final Customer c in store.customers)
              ListTile(
                title: Text(c.name),
                subtitle: Text(
                  [
                    c.phone,
                    c.instagram,
                  ].where((t) => t.isNotEmpty).join('  •  '),
                ),
                onTap: () => Navigator.pop(context, c),
              ),
          ],
        ),
      ),
    );
