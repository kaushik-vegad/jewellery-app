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
      const Text('New customers are added when you save an order.'),
      const SizedBox(height: 8),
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
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        title: Text(customer.name),
        subtitle: Text('Orders: ${store.ordersOf(customer).length}'),
        trailing: due > 0 ? Tag('${rupees(due)} due', warnColor) : null,
        onTap: () => openPage<void>(context, CustomerPage(customer)),
      ),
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
        if (customer.phone.isNotEmpty) ValueRow('Phone', customer.phone),
        if (customer.instagram.isNotEmpty)
          ValueRow('Instagram', customer.instagram),
        if (customer.address.isNotEmpty) ValueRow('Address', customer.address),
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
    builder: (context) => [
      if (store.isOwner) ...[
        _link(
          context,
          Icons.local_shipping_outlined,
          'Purchases',
          const PurchasesPage(),
        ),
        _link(
          context,
          Icons.payments_outlined,
          'Expenses',
          const ExpensesPage(),
        ),
        _link(context, Icons.bar_chart, 'Reports', const ReportsPage()),
        _link(
          context,
          Icons.history,
          'Stock corrections',
          const StockChangesPage(),
        ),
      ],
      ListTile(
        leading: const Icon(Icons.switch_account_outlined),
        title: const Text('Switch user'),
        subtitle: Text('Now using: ${store.userName}'),
        onTap: () => store.setUser(null),
      ),
    ],
  );

  Widget _link(BuildContext context, IconData icon, String text, Widget page) =>
      ListTile(
        leading: Icon(icon),
        title: Text(text),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openPage<void>(context, page),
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
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(c.item),
          subtitle: Text('${c.reason}, ${dateText(c.date)}, by ${c.by}'),
          trailing: Text(c.qty > 0 ? '+${c.qty}' : '${c.qty}'),
        ),
    ],
  );
}

// ---------- Purchases ----------

class PurchasesPage extends StatelessWidget {
  const PurchasesPage({super.key});

  @override
  Widget build(BuildContext context) => LivePage(
    title: 'Purchases',
    action: FloatingActionButton.extended(
      heroTag: 'purchase',
      onPressed: () => openPage<void>(context, const NewPurchasePage()),
      icon: const Icon(Icons.add),
      label: const Text('New purchase'),
    ),
    builder: (context) => [
      if (store.purchases.isEmpty) const EmptyNote('No purchases yet.'),
      for (final Purchase p in store.purchases)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.supplier.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text('${dateText(p.date)}, by ${p.by}'),
                const SizedBox(height: 6),
                for (final PurchaseLine l in p.lines)
                  ValueRow(
                    '${l.product.name} (${l.variant.name}) x${l.qty}',
                    rupees(l.value),
                  ),
                if (p.transport > 0) ValueRow('Transport', rupees(p.transport)),
                ValueRow('Total', rupees(p.total), strong: true),
                if (p.due > 0) ...[
                  ValueRow('You owe', rupees(p.due), strong: true),
                  FilledButton.tonal(
                    onPressed: () => _pay(context, p),
                    child: const Text('Pay supplier'),
                  ),
                ],
              ],
            ),
          ),
        ),
    ],
  );

  Future<void> _pay(BuildContext context, Purchase p) async {
    final PaymentEntry? e = await askPayment(
      context,
      'Paid to ${p.supplier.name}',
      p.due,
      methods: const [],
    );
    if (e == null) return;
    if (e.amount > p.due) {
      if (context.mounted) {
        showNote(context, 'Amount is more than ${rupees(p.due)}');
      }
      return;
    }
    store.paySupplier(p, e.amount);
  }
}

class _BuyLine {
  _BuyLine(this.product, this.variant)
    : cost = TextEditingController(text: '${product.cost.round()}');
  final Product product;
  final Variant variant;
  final TextEditingController qty = TextEditingController(text: '1');
  final TextEditingController cost;
}

class NewPurchasePage extends StatefulWidget {
  const NewPurchasePage({super.key});

  @override
  State<NewPurchasePage> createState() => _NewPurchasePageState();
}

class _NewPurchasePageState extends State<NewPurchasePage> {
  final TextEditingController _supplier = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _transport = TextEditingController();
  final TextEditingController _paid = TextEditingController();
  final List<_BuyLine> _lines = [];

  int get _total =>
      _lines.fold<int>(0, (s, l) => s + numberOf(l.qty) * numberOf(l.cost)) +
      numberOf(_transport);

  void _redraw(String _) => setState(() {});

  Future<void> _addItem() async {
    final PickedItem? p = await pickItem(
      context,
      allowCombos: false,
      needStock: false,
    );
    final Variant? v = p?.variant;
    if (p == null || v == null || !mounted) return;
    setState(() => _lines.add(_BuyLine(p.product, v)));
  }

  void _save() {
    final String name = _supplier.text.trim();
    String problem = '';
    if (name.isEmpty) {
      problem = 'Add the supplier name';
    } else if (_lines.isEmpty || _lines.any((l) => numberOf(l.qty) == 0)) {
      problem = 'Add items with a quantity';
    } else if (numberOf(_paid) > _total) {
      problem = 'Paid amount is more than the total';
    }
    if (problem.isNotEmpty) {
      showNote(context, problem);
      return;
    }
    final Supplier supplier = store.suppliers.firstWhere(
      (s) => s.name.toLowerCase() == name.toLowerCase(),
      orElse: () => Supplier(name, ''),
    );
    if (_phone.text.trim().isNotEmpty) supplier.phone = _phone.text.trim();
    store.addPurchase(
      Purchase(
        date: DateTime.now(),
        supplier: supplier,
        lines: [
          for (final _BuyLine l in _lines)
            PurchaseLine(
              l.product,
              l.variant,
              numberOf(l.qty),
              numberOf(l.cost),
            ),
        ],
        transport: numberOf(_transport),
        paid: numberOf(_paid),
        by: store.userName,
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('New purchase')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Field('Supplier name', _supplier),
          Wrap(
            spacing: 8,
            children: [
              for (final Supplier s in store.suppliers)
                ActionChip(
                  label: Text(s.name),
                  onPressed: () => setState(() {
                    _supplier.text = s.name;
                    _phone.text = s.phone;
                  }),
                ),
            ],
          ),
          Field('Supplier phone', _phone),
          const Heading('Items'),
          const Text('For a new design, add it in Stock first with 0 pieces.'),
          for (final _BuyLine l in _lines)
            Column(
              key: ObjectKey(l),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('${l.product.name} (${l.variant.name})'),
                    ),
                    IconButton(
                      tooltip: 'Remove',
                      onPressed: () => setState(() => _lines.remove(l)),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: Field(
                        'Pieces',
                        l.qty,
                        number: true,
                        onChanged: _redraw,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Field(
                        'Cost each',
                        l.cost,
                        money: true,
                        onChanged: _redraw,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _addItem, child: const Text('Add item')),
          const SizedBox(height: 8),
          Field('Transport cost', _transport, money: true, onChanged: _redraw),
          Field('Paid now', _paid, money: true),
          ValueRow('Total', rupees(_total), strong: true),
          const SizedBox(height: 12),
          FilledButton(onPressed: _save, child: const Text('Save purchase')),
        ],
      ),
    ),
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
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(e.note.isEmpty ? e.type : '${e.type}: ${e.note}'),
          subtitle: Text('${dateText(e.date)}, by ${e.by}'),
          trailing: Text(rupees(e.amount)),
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

  void _save() {
    if (numberOf(_amount) == 0) {
      showNote(context, 'Add the amount');
      return;
    }
    store.addExpense(
      Expense(
        DateTime.now(),
        _type,
        numberOf(_amount),
        _note.text.trim(),
        store.userName,
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('New expense')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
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
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: const Text('Save expense')),
        ],
      ),
    ),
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
          options: const ['Today', 'Last 7 days', 'This month', 'Choose dates'],
          value: _period,
          onPick: _pick,
        ),
        const SizedBox(height: 4),
        Text('${dateText(_from)} to ${dateText(_to)}'),
        const Heading('Profit'),
        ValueRow('Sales (${r.orderCount} orders)', rupees(r.sales)),
        ValueRow('Item cost', '-${rupees(r.itemCost)}'),
        ValueRow('Courier paid', '-${rupees(r.courierPaid)}'),
        ValueRow('Expenses', '-${rupees(r.expenses)}'),
        ValueRow('Damaged, lost or gifted', '-${rupees(r.stockLoss)}'),
        const Divider(),
        ValueRow('Profit', rupees(r.profit), strong: true),
        const Text('Sales count when ordered, even if payment is pending.'),
        const Heading('Sales by source'),
        if (bySource.isEmpty) const EmptyNote('No sales in these dates.'),
        for (final MapEntry<String, int> e in bySource) ...[
          ValueRow(e.key, rupees(e.value)),
          LinearProgressIndicator(
            value: r.sales == 0 ? 0.0 : e.value / r.sales,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
          ),
        ],
        const Heading('Best sellers'),
        if (best.isEmpty) const EmptyNote('No items sold in these dates.'),
        for (final MapEntry<Product, int> e in best.take(5))
          ValueRow(e.key.name, '${e.value} sold'),
        const Heading('Not sold in 30 days'),
        if (slow.isEmpty) const EmptyNote('Everything in stock is selling.'),
        for (final Product p in slow) ProductCard(p),
        const Heading('Stock now'),
        ValueRow('Value at cost', rupees(store.stockValue), strong: true),
      ];
    },
  );
}
