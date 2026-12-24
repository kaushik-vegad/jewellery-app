import 'dart:math';

import 'package:flutter/material.dart';

import 'data.dart';
import 'orders.dart';
import 'stock.dart';
import 'widgets.dart';

// ---------- Customers ----------

class CustomersTab extends StatelessWidget {
  const CustomersTab({super.key});

  @override
  Widget build(BuildContext context) => LivePage(
    title: 'Customers',
    builder: (context) => [
      const Text(
        'New customers are added when you save an order.',
        style: TextStyle(color: dim),
      ),
      for (final Customer c in store.customers) CustomerCard(c),
    ],
  );
}

class CustomerCard extends StatelessWidget {
  const CustomerCard(this.customer, {super.key});
  final Customer customer;

  @override
  Widget build(BuildContext context) {
    final int due = store.dueFrom(customer);
    return PictureCard(
      title: customer.name,
      lines: ['Orders: ${store.ordersOf(customer).length}'],
      trailing: due > 0 ? Tag('${rupees(due)} due', warnColor) : null,
      onTap: () => openPage<void>(context, CustomerPage(customer)),
    );
  }
}

class CustomerPage extends StatelessWidget {
  const CustomerPage(this.customer, {super.key});
  final Customer customer;

  @override
  Widget build(BuildContext context) => LivePage(
    title: customer.name,
    builder: (context) {
      final List<ShopOrder> orders = store.ordersOf(customer);
      return [
        for (final (String label, String value) in [
          ('Phone', customer.phone),
          ('Instagram', customer.instagram),
          ('Address', customer.address),
        ])
          if (value.isNotEmpty) ValueRow(label, value),
        ValueRow(
          'Total bought',
          rupees(orders.fold<int>(0, (s, o) => s + o.total)),
        ),
        ValueRow('Money due', rupees(store.dueFrom(customer)), strong: true),
        const Heading('Orders'),
        for (final ShopOrder o in orders) OrderCard(o),
      ];
    },
  );
}

// ---------- More ----------

class MoreTab extends StatelessWidget {
  const MoreTab({super.key});

  @override
  Widget build(BuildContext context) => LivePage(
    title: 'More',
    builder: (context) {
      Widget link(String title, String about, Widget page) => PictureCard(
        title: title,
        lines: [about],
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openPage<void>(context, page),
      );
      return [
        if (store.isOwner) ...[
          link(
            'Purchases',
            'Stock bought and money owed to suppliers',
            const PurchasesPage(),
          ),
          link(
            'Expenses',
            'Packaging, ads and other costs',
            const ExpensesPage(),
          ),
          link(
            'Reports',
            'Sales, profit, best sellers and slow stock',
            const ReportsPage(),
          ),
          link(
            'Categories',
            'Add your own or remove unused ones',
            const CategoriesPage(),
          ),
          link(
            'Stock corrections',
            'Damaged, lost, gifted or recounted pieces',
            const StockChangesPage(),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          'Signed in as ${store.userName}'
          '${store.isTrial ? '. Trial version, saved only on this phone.' : ''}',
          style: const TextStyle(color: dim),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () async {
            final bool ok =
                store.isTrial ||
                await confirm(
                  context,
                  'Sign out?',
                  'Your records stay safe online. You need the internet and '
                      'your password to sign in again.',
                  'Sign out',
                );
            if (ok) await store.signOut();
          },
          child: Text(store.isTrial ? 'Switch between owner and helper' : 'Sign out'),
        ),
        if (store.isTrial)
          TextButton(
            onPressed: () async {
              final bool ok = await confirm(
                context,
                'Clear your test entries?',
                'The app goes back to the first sample data.',
                'Clear entries',
              );
              if (ok) await store.resetSample();
            },
            child: const Text(
              'Clear my test entries',
              style: TextStyle(color: badColor),
            ),
          ),
      ];
    },
  );
}

class CategoriesPage extends StatelessWidget {
  const CategoriesPage({super.key});

  @override
  Widget build(BuildContext context) => LivePage(
    title: 'Categories',
    builder: (context) => [
      FilledButton(
        onPressed: () => newCategory(context),
        child: const Text('+ New category'),
      ),
      const SizedBox(height: 8),
      for (final ItemCategory c in store.categories)
        () {
          final int n = store.products.where((p) => p.category == c.name).length;
          return PictureCard(
            picture: Picture(category: c.name),
            title: c.name,
            lines: ['Codes start with ${c.prefix}-', 'Items: $n'],
            trailing: n > 0 || c.name == 'Other'
                ? null
                : TextButton(
                    onPressed: () =>
                        save(context, () => store.removeCategory(c.name)),
                    child: const Text('Remove'),
                  ),
          );
        }(),
    ],
  );
}

class StockChangesPage extends StatelessWidget {
  const StockChangesPage({super.key});

  @override
  Widget build(BuildContext context) => LivePage(
    title: 'Stock corrections',
    builder: (context) => [
      if (store.stockChanges.isEmpty)
        const EmptyNote('No corrections yet. Open a product to correct stock.'),
      for (final StockChange c in store.stockChanges)
        PictureCard(
          title: c.item,
          lines: ['${c.reason}, ${dateText(c.date)}, by ${c.by}'],
          trailing: Text(
            c.qty > 0 ? '+${c.qty}' : '${c.qty}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
    ],
  );
}

// ---------- Purchases ----------

class PurchasesPage extends StatefulWidget {
  const PurchasesPage({super.key});

  @override
  State<PurchasesPage> createState() => _PurchasesPageState();
}

class _PurchasesPageState extends State<PurchasesPage> {
  final TextEditingController _search = TextEditingController();

  @override
  Widget build(BuildContext context) => LivePage(
    title: 'Purchases',
    action: FloatingActionButton.extended(
      heroTag: 'purchase',
      onPressed: () => openPage<void>(context, const NewPurchasePage()),
      icon: const Icon(Icons.add),
      label: const Text('New purchase'),
    ),
    builder: (context) {
      final List<Purchase> list = store.searchPurchases(_search.text);
      return [
        SearchBox(_search, () => setState(() {})),
        if (list.isEmpty) const EmptyNote('No purchases here yet.'),
        for (final Purchase p in list) _card(context, p),
      ];
    },
  );

  Widget _card(BuildContext context, Purchase p) => PictureCard(
    title: p.supplier.name,
    lines: [
      '${dateText(p.date)}${p.bill.isEmpty ? '' : ', bill ${p.bill}'}, '
          'by ${p.by}',
      p.supplier.phone,
    ],
    below: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final String c in store.groupOrder)
          if (p.lines.any((l) => l.product.category == c)) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                c,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            for (final PurchaseLine l in p.lines.where(
              (l) => l.product.category == c,
            ))
              ValueRow(
                '${l.product.codeOf(l.variant)} ${l.title}, '
                '${l.qty} x ${rupees(l.unitCost)}'
                '${l.code.isEmpty ? '' : ', purchase code ${l.code}'}',
                rupees(l.value),
              ),
          ],
        if (p.transport > 0) ValueRow('Transport', rupees(p.transport)),
        ValueRow('Total', rupees(p.total), strong: true),
        if (p.due > 0) ...[
          ValueRow('You owe', rupees(p.due), strong: true),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _pay(context, p),
            child: const Text('Pay supplier'),
          ),
        ],
      ],
    ),
  );

  Future<void> _pay(BuildContext context, Purchase p) async {
    final (int, String)? a = await askNumber(
      context,
      'Pay ${p.supplier.name}',
      'Amount',
      p.due,
    );
    if (a == null || !context.mounted) return;
    await save(
      context,
      () => store.paySupplier(p, a.$1),
      done: 'Payment saved',
    );
  }
}

class _BuyLine {
  _BuyLine(this.draft)
    : qty = TextEditingController(text: '${draft.qty}'),
      cost = TextEditingController(text: '${draft.unitCost}'),
      code = TextEditingController(text: draft.code);
  final BuyDraft draft;
  final TextEditingController qty;
  final TextEditingController cost;
  final TextEditingController code;

  int get value => numberOf(qty) * numberOf(cost);
  BuyDraft read() => draft
    ..qty = numberOf(qty)
    ..unitCost = numberOf(cost)
    ..code = code.text.trim();
}

class NewPurchasePage extends StatefulWidget {
  const NewPurchasePage({super.key});

  @override
  State<NewPurchasePage> createState() => _NewPurchasePageState();
}

class _NewPurchasePageState extends State<NewPurchasePage> {
  final TextEditingController _supplier = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _bill = TextEditingController();
  final TextEditingController _transport = TextEditingController();
  final TextEditingController _paid = TextEditingController();
  final List<_BuyLine> _lines = [];

  int get _total =>
      _lines.fold<int>(0, (s, l) => s + l.value) + numberOf(_transport);

  void _redraw(String _) => setState(() {});

  Future<void> _savedItem() async {
    final PickedItem? p = await openPage<PickedItem>(
      context,
      const PickItemPage(
        allowCombos: false,
        needStock: false,
        allowNewVariant: true,
      ),
    );
    if (p == null || !mounted) return;
    final int? v = p.variant;
    final bool twice = _lines.any(
      (l) =>
          l.draft.product == p.product &&
          l.draft.variant == v &&
          (v != null ||
              l.draft.variantName.toLowerCase() == p.variantName.toLowerCase()),
    );
    if (twice) {
      showNote(context, 'This item is already in the purchase');
      return;
    }
    setState(
      () => _lines.add(
        _BuyLine(
          BuyDraft(
            product: p.product,
            variant: v,
            variantName: v == null ? p.variantName : 'Standard',
            qty: 1,
            unitCost: (p.product.cost ?? 0).round(),
          ),
        ),
      ),
    );
  }

  Future<void> _newItem() async {
    final List<BuyDraft>? drafts = await openPage<List<BuyDraft>>(
      context,
      NewItemPage(pending: _newItems),
    );
    if (drafts == null || !mounted) return;
    setState(() => _lines.addAll(drafts.map(_BuyLine.new)));
  }

  /// New items already typed in this purchase, in order.
  List<NewItem> get _newItems => {
    for (final _BuyLine l in _lines) ?l.draft.newItem,
  }.toList();

  /// The code a line will get when the purchase is saved.
  String _codeOf(BuyDraft d) {
    final Product? p = d.product;
    final int? v = d.variant;
    if (p != null) return v == null ? p.code : p.codeOf(v);
    final int before = _newItems
        .takeWhile((n) => n != d.newItem)
        .where((n) => n.category == d.category)
        .length;
    return store.newCode(d.category, extra: before);
  }

  void _save() {
    final List<BuyDraft> drafts = [for (final _BuyLine l in _lines) l.read()];
    saveAndClose(
      context,
      () => store.addPurchase(
        supplierName: _supplier.text,
        supplierPhone: _phone.text,
        bill: _bill.text,
        drafts: drafts,
        transport: numberOf(_transport),
        paid: numberOf(_paid),
      ),
      done: 'Purchase saved. Stock is updated.',
    );
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'New purchase',
    saveLabel: 'Save purchase ${rupees(_total)}',
    onSave: _save,
    children: [
      if (store.suppliers.isNotEmpty)
        Choice(
          oneLine: true,
          options: [for (final Supplier s in store.suppliers) s.name],
          value: _supplier.text,
          onPick: (name) => setState(() {
            _supplier.text = name;
            _phone.text = store.suppliers
                .firstWhere((s) => s.name == name)
                .phone;
          }),
        ),
      Field('Supplier name', _supplier, onChanged: _redraw),
      Field('Supplier phone', _phone, phone: true),
      Field('Bill no. or purchase no. (optional)', _bill),
      const Heading('Items bought'),
      if (_lines.isEmpty)
        const Text(
          'Choose items you already sell, or add a new item here.',
          style: TextStyle(color: dim),
        ),
      ...grouped<_BuyLine>(_lines, (l) => l.draft.category, _card),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: _savedItem,
        child: const Text('+ Choose saved item'),
      ),
      const SizedBox(height: 8),
      OutlinedButton(onPressed: _newItem, child: const Text('+ Add new item')),
      const Heading('Payment'),
      Row(
        spacing: 8,
        children: [
          Expanded(
            child: Field(
              'Transport cost',
              _transport,
              money: true,
              onChanged: _redraw,
            ),
          ),
          Expanded(child: Field('Paid now', _paid, money: true)),
        ],
      ),
    ],
  );

  String _kind(BuyDraft d) {
    if (d.product == null) return ', new item';
    return d.variant == null ? ', new colour or size' : '';
  }

  Widget _card(_BuyLine l) => PictureCard(
    key: ObjectKey(l),
    picture: Picture(category: l.draft.category, product: l.draft.product),
    title: l.draft.title,
    lines: ['Code ${_codeOf(l.draft)}${_kind(l.draft)}'],
    trailing: IconButton(
      tooltip: 'Remove',
      onPressed: () => setState(() => _lines.remove(l)),
      icon: const Icon(Icons.close),
    ),
    below: Column(
      children: [
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Field('Pieces', l.qty, number: true, onChanged: _redraw),
            ),
            Expanded(
              child: Field('Cost each', l.cost, money: true, onChanged: _redraw),
            ),
          ],
        ),
        Field('Purchase code', l.code),
      ],
    ),
  );
}

/// A design she has not sold before, added inside a purchase.
class NewItemPage extends StatefulWidget {
  const NewItemPage({super.key, required this.pending});
  final List<NewItem> pending;

  @override
  State<NewItemPage> createState() => _NewItemPageState();
}

class _NewItemPageState extends State<NewItemPage> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _code = TextEditingController();
  final TextEditingController _cost = TextEditingController();
  final TextEditingController _price = TextEditingController();
  final List<VariantInput> _variants = [VariantInput()];
  String _category = store.categoryNames.first;
  String _type = itemTypes.first;

  void _add() {
    final List<Variant> list = [
      for (final VariantInput v in _variants) v.toVariant(),
    ];
    String problem = variantProblem(list);
    if (_name.text.trim().isEmpty) {
      problem = 'Add the item name';
    } else if (numberOf(_cost) == 0 || numberOf(_price) == 0) {
      problem = 'Add the cost and selling price';
    } else if (list.any((v) => v.stock == 0)) {
      problem = 'Add the pieces bought';
    }
    if (problem.isNotEmpty) {
      showNote(context, problem);
      return;
    }
    final NewItem item = NewItem(
      _name.text.trim(),
      _category,
      _type,
      numberOf(_price),
    );
    Navigator.pop(context, [
      for (final Variant v in list)
        BuyDraft(
          newItem: item,
          variantName: v.name,
          qty: v.stock,
          unitCost: numberOf(_cost),
          code: _code.text.trim(),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'New item',
    saveLabel: 'Add to purchase',
    onSave: _add,
    children: [
      ValueRow(
        'Item code',
        store.newCode(
          _category,
          extra: widget.pending.where((n) => n.category == _category).length,
        ),
        strong: true,
      ),
      const Heading('Category'),
      CategoryChoice(
        value: _category,
        onPick: (c) => setState(() => _category = c),
      ),
      const Heading('Type'),
      Choice(
        options: itemTypes,
        value: _type,
        onPick: (t) => setState(() => _type = t),
      ),
      const SizedBox(height: 8),
      Field('Purchase code (from the bill or tag)', _code),
      Field('Item name', _name),
      Row(
        spacing: 8,
        children: [
          Expanded(child: Field('Cost each', _cost, money: true)),
          Expanded(child: Field('Selling price', _price, money: true)),
        ],
      ),
      const Heading('Pieces bought'),
      VariantFields(
        _variants,
        onAdd: () => setState(() => _variants.add(VariantInput())),
      ),
      const SizedBox(height: 10),
      const Text(
        'You can add a photo later from Stock.',
        style: TextStyle(color: dim),
      ),
    ],
  );
}

// ---------- Expenses ----------

class ExpensesPage extends StatelessWidget {
  const ExpensesPage({super.key});

  @override
  Widget build(BuildContext context) => LivePage(
    title: 'Expenses',
    action: FloatingActionButton.extended(
      heroTag: 'expense',
      onPressed: () => openPage<void>(context, const NewExpensePage()),
      icon: const Icon(Icons.add),
      label: const Text('New expense'),
    ),
    builder: (context) => [
      if (store.expenses.isEmpty) const EmptyNote('No expenses yet.'),
      for (final Expense e in store.expenses)
        PictureCard(
          title: e.note.isEmpty ? e.type : '${e.type}: ${e.note}',
          lines: ['${dateText(e.date)}, by ${e.by}'],
          trailing: Text(
            rupees(e.amount),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
    ],
  );
}

class NewExpensePage extends StatefulWidget {
  const NewExpensePage({super.key});

  @override
  State<NewExpensePage> createState() => _NewExpensePageState();
}

class _NewExpensePageState extends State<NewExpensePage> {
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _note = TextEditingController();
  String _type = expenseTypes.first;

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'New expense',
    saveLabel: 'Save expense',
    onSave: () => saveAndClose(
      context,
      () => store.addExpense(_type, numberOf(_amount), _note.text),
      done: 'Expense saved',
    ),
    children: [
      const SizedBox(height: 8),
      Choice(
        options: expenseTypes,
        value: _type,
        onPick: (t) => setState(() => _type = t),
      ),
      Field('Amount', _amount, money: true),
      Field('Note (optional)', _note),
      const Text(
        'Do not add order courier charges here. They are counted when an '
        'order is marked as Shipped.',
        style: TextStyle(color: dim),
      ),
    ],
  );
}

// ---------- Reports ----------

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  String _period = 'Last 7 days';
  DateTime _from = DateTime.now().subtract(const Duration(days: 6));
  DateTime _to = DateTime.now();

  Future<void> _pick(String period) async {
    final DateTime now = DateTime.now();
    DateTime from = now;
    DateTime to = now;
    if (period == 'Last 7 days') from = now.subtract(const Duration(days: 6));
    if (period == 'This month') from = DateTime(now.year, now.month);
    if (period == 'Choose dates') {
      final DateTimeRange? r = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2024),
        lastDate: now,
      );
      if (r == null) return;
      from = r.start;
      to = r.end;
    }
    if (!mounted) return;
    setState(() {
      _period = period;
      _from = from;
      _to = to;
    });
  }

  Widget _bar(String label, String value, double part) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 16))),
            Text(value, style: const TextStyle(fontSize: 16)),
          ],
        ),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          value: part,
          minHeight: 9,
          backgroundColor: lineColor,
          borderRadius: BorderRadius.circular(5),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => LivePage(
    title: 'Reports',
    builder: (context) {
      final Report r = store.report(_from, _to);
      final List<MapEntry<Product, int>> best = r.sold.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final List<MapEntry<String, int>> bySource = r.bySource.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final List<Product> slow = store.slowStock;
      return [
        Choice(
          oneLine: true,
          options: const ['Today', 'Last 7 days', 'This month', 'Choose dates'],
          value: _period,
          onPick: _pick,
        ),
        Text(
          '${dateText(_from)} to ${dateText(_to)}',
          style: const TextStyle(color: dim),
        ),
        const SizedBox(height: 10),
        const Text('Profit', style: TextStyle(fontSize: 16)),
        Text(
          rupees(r.profit),
          style: const TextStyle(
            fontFamily: titleFont,
            fontSize: 46,
            height: 1.15,
          ),
        ),
        ValueRow('Sales, orders: ${r.orderCount}', rupees(r.sales)),
        ValueRow('Item cost', rupees(-r.itemCost)),
        ValueRow('Courier paid', rupees(-r.courierPaid)),
        ValueRow('Expenses', rupees(-r.expenses)),
        ValueRow('Damaged, lost or gifted', rupees(-r.stockLoss)),
        const SizedBox(height: 6),
        const Text(
          'Sales count when ordered, even if payment is pending.',
          style: TextStyle(color: dim),
        ),
        const Heading('Sales by source'),
        if (bySource.isEmpty) const EmptyNote('No sales in these dates.'),
        for (final MapEntry<String, int> e in bySource)
          _bar(e.key, rupees(e.value), max(0, e.value) / max(1, r.sales)),
        const Heading('Best sellers'),
        if (best.isEmpty) const EmptyNote('No items sold in these dates.'),
        for (final MapEntry<Product, int> e in best.take(5))
          _bar(e.key.name, '${e.value} sold', e.value / best.first.value),
        const Heading('Not sold in 30 days'),
        if (slow.isEmpty) const EmptyNote('Everything in stock is selling.'),
        for (final Product p in slow) ProductCard(p),
        const Heading('Stock now'),
        ValueRow('Value at cost', rupees(store.stockValue), strong: true),
      ];
    },
  );
}
