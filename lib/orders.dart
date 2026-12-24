import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data.dart';
import 'stock.dart';
import 'widgets.dart';

class NewOrderButton extends StatelessWidget {
  const NewOrderButton({super.key, required this.heroTag});
  final String heroTag;

  @override
  Widget build(BuildContext context) => FloatingActionButton.extended(
    heroTag: heroTag,
    onPressed: () => openPage<void>(context, const NewOrderPage()),
    icon: const Icon(Icons.add),
    label: const Text('New order'),
  );
}

class OrdersTab extends StatefulWidget {
  const OrdersTab({super.key});

  @override
  State<OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<OrdersTab> {
  String _filter = 'Open';
  int _limit = 50;

  bool _show(ShopOrder o) {
    switch (_filter) {
      case 'Open':
        return o.isOpen;
      case 'Money due':
        return o.due > 0;
      case 'Custom':
        return o.isCustom;
      case 'All':
        return true;
      default:
        return o.status == _filter;
    }
  }

  @override
  Widget build(BuildContext context) => LivePage(
    title: 'Orders',
    action: const NewOrderButton(heroTag: 'orders'),
    builder: (context) {
      final List<ShopOrder> list = store.orders.where(_show).toList();
      return [
        Choice(
          oneLine: true,
          options: const [
            'Open',
            'Money due',
            'Custom',
            'Shipped',
            'Delivered',
            'Returned',
            'Cancelled',
            'All',
          ],
          value: _filter,
          onPick: (f) => setState(() {
            _filter = f;
            _limit = 50;
          }),
        ),
        if (list.isEmpty) const EmptyNote('No orders here yet.'),
        for (final ShopOrder o in list.take(_limit)) OrderCard(o),
        if (list.length > _limit)
          OutlinedButton(
            onPressed: () => setState(() => _limit += 50),
            child: Text('Show more (${list.length - _limit})'),
          ),
      ];
    },
  );
}

class OrderCard extends StatelessWidget {
  const OrderCard(this.order, {super.key});
  final ShopOrder order;

  @override
  Widget build(BuildContext context) => PictureCard(
    picture: order.lines.isEmpty
        ? const Picture(category: 'Other')
        : Picture.of(order.lines.first.product),
    title: '#${order.number} ${order.customer.name}',
    lines: [order.summary],
    trailing: Text(
      rupees(order.total),
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
    ),
    below: Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        Tag(order.status, statusColor(order.status)),
        Tag(
          order.due > 0 ? '${rupees(order.due)} due' : order.payStatus,
          payColor(order),
        ),
        Tag(order.source, dim),
      ],
    ),
    onTap: () => openPage<void>(context, OrderPage(order)),
  );
}

// ---------- New order ----------

class NewOrderPage extends StatefulWidget {
  const NewOrderPage({super.key});

  @override
  State<NewOrderPage> createState() => _NewOrderPageState();
}

class _NewOrderPageState extends State<NewOrderPage> {
  final List<OrderLine> _lines = [];
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _insta = TextEditingController();
  final TextEditingController _address = TextEditingController();
  final TextEditingController _discount = TextEditingController();
  final TextEditingController _shipping = TextEditingController();
  final TextEditingController _part = TextEditingController();
  final TextEditingController _note = TextEditingController();
  final TextEditingController _agreed = TextEditingController();
  Customer? _saved;
  String _source = sources.first;
  String _method = payMethods.first;
  String _pay = 'Paid full';
  bool _custom = false;
  DateTime? _due;

  bool get _home => _source == 'Home';

  int get _items => _custom
      ? numberOf(_agreed)
      : _lines.fold<int>(0, (s, l) => s + l.price * l.qty);
  int get _ship => _home ? 0 : numberOf(_shipping);
  int get _total => _items - numberOf(_discount) + _ship;

  Future<void> _addItem() async {
    final PickedItem? p = await openPage<PickedItem>(
      context,
      const PickItemPage(),
    );
    if (p == null || !mounted) return;
    setState(() {
      final int i = _lines.indexWhere(
        (l) => l.product == p.product && l.variant == p.variant,
      );
      if (i < 0) {
        _lines.add(p.toLine(1));
      } else {
        _lines[i].qty++;
      }
    });
  }

  Future<void> _oldCustomer() async {
    final Customer? c = await openPage<Customer>(
      context,
      const PickCustomerPage(),
    );
    if (c == null || !mounted) return;
    setState(() {
      _saved = c;
      _name.text = c.name;
      _phone.text = c.phone;
      _insta.text = c.instagram;
      _address.text = c.address;
    });
  }

  Future<void> _pickDue() async {
    final DateTime now = DateTime.now();
    final DateTime? d = await showDatePicker(
      context: context,
      initialDate: _due ?? now.add(const Duration(days: 7)),
      firstDate: dayOf(now),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (d != null && mounted) setState(() => _due = d);
  }

  void _save() {
    final int total = _total;
    final int discount = numberOf(_discount);
    String problem = '';
    if (_custom && (_note.text.trim().isEmpty || numberOf(_agreed) == 0)) {
      problem = 'Describe the custom piece and add the agreed price';
    } else if (!_custom && _lines.isEmpty) {
      problem = 'Add at least one item';
    } else if (_name.text.trim().isEmpty && !_home) {
      problem = 'Add the customer name';
    } else if (discount > _items) {
      problem = 'Discount is more than the item price';
    }
    int paid = 0;
    if (_pay == 'Paid full') paid = total;
    if (_pay == 'Part or advance') {
      paid = numberOf(_part);
      if (problem.isEmpty && (paid == 0 || paid > total)) {
        problem = 'Check the amount received';
      }
    }
    if (problem.isNotEmpty) {
      showNote(context, problem);
      return;
    }
    final String name = _name.text.trim().isEmpty
        ? 'Walk-in customer'
        : _name.text.trim();
    // If the name was changed after picking, treat it as a new customer.
    final Customer? saved = _saved;
    Customer customer;
    if (saved != null && saved.name == name) {
      customer = saved;
    } else if (name == 'Walk-in customer' && _phone.text.trim().isEmpty) {
      customer = store.customers.firstWhere(
        (c) => c.name == name && c.phone.isEmpty,
        orElse: () => Customer(name: name),
      );
    } else {
      customer = Customer(name: name);
    }
    saveAndClose(context, () {
      customer
        ..phone = _phone.text.trim()
        ..instagram = _insta.text.trim()
        ..address = _address.text.trim();
      return store.addOrder(
        customer: customer,
        source: _source,
        lines: _custom ? const [] : _lines,
        discount: discount,
        shipCharged: _ship,
        paidNow: paid,
        payMethod: _method,
        isCustom: _custom,
        customNote: _custom ? _note.text.trim() : '',
        customPrice: _custom ? numberOf(_agreed) : 0,
        dueDate: _custom ? _due : null,
      );
    }, done: 'Order saved');
  }

  void _redraw(String _) => setState(() {});

  @override
  Widget build(BuildContext context) {
    final DateTime? due = _due;
    return FormPage(
      title: 'New order',
      saveLabel: 'Save order ${rupees(_total)}',
      onSave: _save,
      children: [
        const Heading('Where did the order come from?'),
        Choice(
          options: sources,
          value: _source,
          onPick: (s) => setState(() => _source = s),
        ),
        Choice(
          options: const ['Ready items', 'Custom order'],
          value: _custom ? 'Custom order' : 'Ready items',
          onPick: (v) => setState(() => _custom = v == 'Custom order'),
        ),
        if (_custom) ...[
          Field('What to make', _note, lines: 2),
          Field('Agreed price', _agreed, money: true, onChanged: _redraw),
          OutlinedButton.icon(
            onPressed: _pickDue,
            icon: const Icon(Icons.event_outlined),
            label: Text(due == null ? 'Choose due date' : 'Due ${dateText(due)}'),
          ),
        ] else ...[
          const Heading('Items'),
          for (final OrderLine l in _lines)
            PictureCard(
              picture: Picture.of(l.product),
              title: l.title,
              lines: [rupees(l.price * l.qty)],
              trailing: QtyStepper(
                value: l.qty,
                onChanged: (q) => setState(() {
                  if (q < 1) {
                    _lines.remove(l);
                  } else {
                    l.qty = q;
                  }
                }),
              ),
            ),
          const SizedBox(height: 6),
          OutlinedButton(onPressed: _addItem, child: const Text('+ Add item')),
        ],
        const Heading('Customer'),
        if (store.customers.isNotEmpty)
          OutlinedButton(
            onPressed: _oldCustomer,
            child: const Text('Choose saved customer'),
          ),
        Field(_home ? 'Name (optional)' : 'Name', _name),
        Field('Phone', _phone, phone: true),
        if (!_home) ...[
          Field('Instagram ID', _insta),
          Field('Address', _address, lines: 2),
        ],
        const Heading('Payment'),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Field(
                'Discount',
                _discount,
                money: true,
                onChanged: _redraw,
              ),
            ),
            if (!_home)
              Expanded(
                child: Field(
                  'Delivery charge',
                  _shipping,
                  money: true,
                  onChanged: _redraw,
                ),
              ),
          ],
        ),
        Choice(
          options: const ['Paid full', 'Part or advance', 'Pay later'],
          value: _pay,
          onPick: (p) => setState(() => _pay = p),
        ),
        if (_pay == 'Part or advance')
          Field('Amount received', _part, money: true),
        if (_pay != 'Pay later')
          Choice(
            options: payMethods,
            value: _method,
            onPick: (m) => setState(() => _method = m),
          ),
      ],
    );
  }
}

class PickCustomerPage extends StatefulWidget {
  const PickCustomerPage({super.key});

  @override
  State<PickCustomerPage> createState() => _PickCustomerPageState();
}

class _PickCustomerPageState extends State<PickCustomerPage> {
  final TextEditingController _search = TextEditingController();

  @override
  Widget build(BuildContext context) => LivePage(
    title: 'Choose customer',
    builder: (context) {
      final String q = _search.text.trim().toLowerCase();
      return [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
            controller: _search,
            decoration: const InputDecoration(
              labelText: 'Search name, phone or Instagram ID',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        for (final Customer c in store.customers.where(
          (c) => '${c.name} ${c.phone} ${c.instagram}'.toLowerCase().contains(q),
        ))
          PictureCard(
            title: c.name,
            lines: [
              [c.phone, c.instagram].where((t) => t.isNotEmpty).join(', '),
            ],
            onTap: () => Navigator.pop(context, c),
          ),
      ];
    },
  );
}

// ---------- One order ----------

class OrderPage extends StatelessWidget {
  const OrderPage(this.order, {super.key});
  final ShopOrder order;

  @override
  Widget build(BuildContext context) => LivePage(
    title: 'Order #${order.number}',
    builder: (context) {
      final ShopOrder o = order;
      final String? next = o.isOpen ? o.nextStatus : null;
      final DateTime? dueDate = o.dueDate;
      return [
        Wrap(
          spacing: 6,
          children: [
            Tag(o.status, statusColor(o.status)),
            Tag(o.payStatus, payColor(o)),
          ],
        ),
        if (next != null) ...[
          const SizedBox(height: 10),
          FilledButton(
            onPressed: () => _next(context, next),
            child: Text('Mark as $next'),
          ),
        ],
        const Heading('Items'),
        if (o.isCustom) ValueRow(o.customNote, rupees(o.customPrice)),
        if (dueDate != null) ValueRow('Due date', dateText(dueDate)),
        for (int i = 0; i < o.lines.length; i++) _line(context, i),
        const Heading('Money'),
        if (o.discountUsed > 0)
          ValueRow('Discount', '-${rupees(o.discountUsed)}'),
        if (o.shipCharged > 0)
          ValueRow('Delivery charge', rupees(o.shipCharged)),
        ValueRow('Total', rupees(o.total), strong: true),
        for (final Payment p in o.payments)
          ValueRow(
            '${dateText(p.date)}, ${p.amount < 0 ? 'refund, ' : ''}${p.method}',
            rupees(p.amount),
          ),
        if (o.due > 0) ...[
          ValueRow('Balance due', rupees(o.due), strong: true),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: () => _pay(context, 'Add payment'),
            child: const Text('Add payment'),
          ),
        ],
        if (o.due < 0) ...[
          ValueRow('Refund due', rupees(-o.due), strong: true),
          if (store.isOwner) ...[
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () => _pay(context, 'Record refund'),
              child: const Text('Record refund'),
            ),
          ],
        ],
        if (store.isOwner) ...[
          const Heading('Profit (owners only)'),
          ValueRow('Item cost', rupees(o.cost)),
          ValueRow('Courier paid', rupees(o.shipPaid)),
          ValueRow('Profit', rupees(o.profit), strong: true),
          if (o.isCustom)
            TextButton(
              onPressed: () => _makingCost(context),
              child: const Text('Enter making cost'),
            ),
        ],
        const Heading('Customer and delivery'),
        for (final (String label, String value) in [
          ('Name', o.customer.name),
          ('Phone', o.customer.phone),
          ('Instagram', o.customer.instagram),
          ('Address', o.customer.address),
          ('Courier', o.courier),
          ('Tracking no.', o.tracking),
          ('Return reason', o.returnNote),
          ('Source', o.source),
          ('Added', '${dateText(o.date)}, by ${o.by}'),
        ])
          if (value.isNotEmpty) ValueRow(label, value),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: store.billText(o)));
            if (context.mounted) {
              showNote(context, 'Bill copied. Paste it in WhatsApp.');
            }
          },
          icon: const Icon(Icons.copy),
          label: const Text('Copy bill for WhatsApp'),
        ),
        if (store.isOwner && o.isOpen)
          TextButton(
            onPressed: () => _cancel(context),
            child: const Text('Cancel order', style: TextStyle(color: badColor)),
          ),
      ];
    },
  );

  Widget _line(BuildContext context, int i) {
    final OrderLine l = order.lines[i];
    return PictureCard(
      picture: Picture.of(l.product),
      title: l.title,
      lines: [
        [
          '${l.qty} x ${rupees(l.price)}',
          if (l.isReplacement) 'sent in exchange',
          if (l.returnedGood > 0) '${l.returnedGood} returned to stock',
          if (l.returnedDamaged > 0) '${l.returnedDamaged} returned damaged',
        ].join(', '),
      ],
      trailing: store.isOwner && order.status == 'Delivered' && l.kept > 0
          ? TextButton(
              onPressed: () => openPage<void>(context, ReturnPage(order, i)),
              child: const Text('Return'),
            )
          : null,
    );
  }

  Future<void> _pay(BuildContext context, String title) async {
    final (int, String)? a = await askNumber(
      context,
      title,
      'Amount',
      order.due.abs(),
      options: payMethods,
    );
    if (a == null || !context.mounted) return;
    await save(
      context,
      () => store.addPayment(order, a.$2, a.$1),
      done: 'Payment saved',
    );
  }

  Future<void> _makingCost(BuildContext context) async {
    final (int, String)? a = await askNumber(
      context,
      'Making cost',
      'Amount',
      order.makingCost,
    );
    if (a == null || !context.mounted) return;
    await save(context, () {
      order.makingCost = a.$1;
      return '';
    });
  }

  Future<void> _cancel(BuildContext context) async {
    final bool ok = await confirm(
      context,
      'Cancel this order?',
      'The pieces go back into stock. Any money received will show as refund '
          'due.',
      'Cancel order',
    );
    if (ok && context.mounted) {
      await save(context, () => store.cancelOrder(order));
    }
  }

  Future<void> _next(BuildContext context, String next) async {
    if (next == 'Shipped' && order.source != 'Home') {
      await openPage<void>(context, ShipPage(order));
      return;
    }
    final String from = order.status;
    await save(context, () => store.setStatus(order, from, next));
  }
}

class ShipPage extends StatefulWidget {
  const ShipPage(this.order, {super.key});
  final ShopOrder order;

  @override
  State<ShipPage> createState() => _ShipPageState();
}

class _ShipPageState extends State<ShipPage> {
  final TextEditingController _courier = TextEditingController();
  final TextEditingController _tracking = TextEditingController();
  final TextEditingController _cost = TextEditingController();
  late final String _from = widget.order.status;

  void _save() {
    final ShopOrder o = widget.order;
    final String from = _from;
    saveAndClose(context, () {
      final String problem = store.setStatus(o, from, 'Shipped');
      if (problem.isNotEmpty) return problem;
      o
        ..courier = _courier.text.trim()
        ..tracking = _tracking.text.trim()
        // Added up, so an exchange counts both parcels.
        ..shipPaid += numberOf(_cost);
      return '';
    }, done: 'Order marked as Shipped');
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Ship order #${widget.order.number}',
    saveLabel: 'Mark as Shipped',
    onSave: _save,
    children: [
      Field('Courier name', _courier),
      Field('Tracking number', _tracking),
      Field('Amount paid to courier', _cost, money: true),
    ],
  );
}

class ReturnPage extends StatefulWidget {
  const ReturnPage(this.order, this.lineIndex, {super.key});
  final ShopOrder order;
  final int lineIndex;

  @override
  State<ReturnPage> createState() => _ReturnPageState();
}

class _ReturnPageState extends State<ReturnPage> {
  static const String _good = 'Can be sold again';
  int _qty = 1;
  String _condition = _good;
  String _reason = returnReasons.first;
  PickedItem? _swap;

  OrderLine get _line => widget.order.lines[widget.lineIndex];

  Future<void> _pickSwap() async {
    final PickedItem? p = await openPage<PickedItem>(
      context,
      const PickItemPage(),
    );
    if (p != null && mounted) setState(() => _swap = p);
  }

  void _save() => saveAndClose(
    context,
    () => store.returnItem(
      widget.order,
      widget.lineIndex,
      qty: _qty,
      resaleable: _condition == _good,
      reason: _reason,
      replacement: _swap?.toLine(_qty, isReplacement: true),
    ),
    done: _swap == null ? 'Return saved' : 'Exchange saved',
  );

  @override
  Widget build(BuildContext context) {
    final PickedItem? swap = _swap;
    return FormPage(
      title: 'Return or exchange',
      saveLabel: swap == null ? 'Save return' : 'Save exchange',
      onSave: _save,
      children: [
        PictureCard(
          picture: Picture.of(_line.product),
          title: _line.title,
          lines: const ['Pieces coming back'],
          trailing: QtyStepper(
            value: _qty,
            onChanged: (q) {
              if (q >= 1 && q <= _line.kept) setState(() => _qty = q);
            },
          ),
        ),
        const Heading('Condition'),
        Choice(
          options: const [_good, 'Damaged'],
          value: _condition,
          onPick: (c) => setState(() => _condition = c),
        ),
        const Heading('Reason'),
        Choice(
          options: returnReasons,
          value: _reason,
          onPick: (r) => setState(() => _reason = r),
        ),
        const Heading('Exchange (optional)'),
        if (swap != null)
          PictureCard(
            picture: Picture.of(swap.product),
            title: swap.toLine(1).title,
            lines: ['$_qty x ${rupees(swap.product.price)}'],
            trailing: IconButton(
              tooltip: 'Remove',
              onPressed: () => setState(() => _swap = null),
              icon: const Icon(Icons.close),
            ),
          ),
        OutlinedButton(
          onPressed: _pickSwap,
          child: Text(swap == null ? 'Choose replacement item' : 'Change item'),
        ),
        const SizedBox(height: 12),
        const Text(
          'After saving, the order shows the amount to refund or collect. '
          'The delivery charge is not refunded.',
          style: TextStyle(color: dim),
        ),
      ],
    );
  }
}
