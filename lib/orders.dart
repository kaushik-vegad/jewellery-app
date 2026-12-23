import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data.dart';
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
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Choice(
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
            onPick: (f) => setState(() => _filter = f),
          ),
        ),
        if (list.isEmpty) const EmptyNote('No orders here yet.'),
        for (final ShopOrder o in list) OrderCard(o),
      ];
    },
  );
}

class OrderCard extends StatelessWidget {
  const OrderCard(this.order, {super.key});
  final ShopOrder order;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => openPage<void>(context, OrderPage(order)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '#${order.number}  ${order.customer.name}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                  rupees(order.total),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(order.summary, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                Tag(order.status, statusColor(order.status)),
                Tag(
                  order.due > 0 ? '${rupees(order.due)} due' : order.payStatus,
                  payColor(order),
                ),
                Tag(order.source, Colors.black54),
              ],
            ),
          ],
        ),
      ),
    ),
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
    final PickedItem? p = await pickItem(context);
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
    final Customer? c = await pickCustomer(context);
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
    String problem = '';
    if (_custom && (_note.text.trim().isEmpty || numberOf(_agreed) == 0)) {
      problem = 'Describe the custom piece and add the agreed price';
    } else if (!_custom && _lines.isEmpty) {
      problem = 'Add at least one item';
    } else if (_name.text.trim().isEmpty && !_home) {
      problem = 'Add the customer name';
    } else if (numberOf(_discount) > _items) {
      problem = 'Discount is more than the item price';
    }
    int paid = 0;
    if (_pay == 'Paid full') paid = _total;
    if (_pay == 'Part or advance') {
      paid = numberOf(_part);
      if (problem.isEmpty && (paid == 0 || paid > _total)) {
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
    final Customer customer = saved != null && saved.name == name
        ? saved
        : Customer(name: name);
    final String result = store.addOrder(
      customer: customer,
      source: _source,
      lines: _custom ? const [] : _lines,
      discount: numberOf(_discount),
      shipCharged: _ship,
      paidNow: paid,
      payMethod: _method,
      isCustom: _custom,
      customNote: _note.text.trim(),
      customPrice: numberOf(_agreed),
      dueDate: _custom ? _due : null,
    );
    if (result.isNotEmpty) {
      showNote(context, result);
      return;
    }
    customer.phone = _phone.text.trim();
    customer.instagram = _insta.text.trim();
    customer.address = _address.text.trim();
    store.changed();
    showNote(context, 'Order #${store.orders.first.number} saved');
    Navigator.pop(context);
  }

  void _redraw(String _) => setState(() {});

  @override
  Widget build(BuildContext context) {
    final DateTime? due = _due;
    return Scaffold(
      appBar: AppBar(title: const Text('New order')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _save,
            child: Text('Save order  ${rupees(_total)}'),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          const Heading('Where did the order come from?'),
          Choice(
            options: sources,
            value: _source,
            onPick: (s) => setState(() => _source = s),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Custom order'),
            subtitle: const Text('Made specially for this customer'),
            value: _custom,
            onChanged: (v) => setState(() => _custom = v),
          ),
          if (_custom) ...[
            Field('What to make', _note, lines: 2),
            Field('Agreed price', _agreed, money: true, onChanged: _redraw),
            OutlinedButton.icon(
              onPressed: _pickDue,
              icon: const Icon(Icons.event_outlined),
              label: Text(
                due == null ? 'Choose due date' : 'Due ${dateText(due)}',
              ),
            ),
          ] else ...[
            const Heading('Items'),
            for (final OrderLine l in _lines)
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Text(l.title), Text(rupees(l.price * l.qty))],
                    ),
                  ),
                  QtyStepper(
                    value: l.qty,
                    onChanged: (q) => setState(() {
                      if (q < 1) {
                        _lines.remove(l);
                      } else {
                        l.qty = q;
                      }
                    }),
                  ),
                ],
              ),
            OutlinedButton.icon(
              onPressed: _addItem,
              icon: const Icon(Icons.add),
              label: const Text('Add item'),
            ),
          ],
          const Heading('Customer'),
          OutlinedButton(
            onPressed: _oldCustomer,
            child: const Text('Choose saved customer'),
          ),
          Field(_home ? 'Name (optional)' : 'Name', _name),
          Field('Phone', _phone),
          if (!_home) ...[
            Field('Instagram ID', _insta),
            Field('Address', _address, lines: 2),
          ],
          const Heading('Payment'),
          Field('Discount', _discount, money: true, onChanged: _redraw),
          if (!_home)
            Field(
              'Delivery charge',
              _shipping,
              money: true,
              onChanged: _redraw,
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
      ),
    );
  }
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
      final List<String> flow = o.isCustom ? customFlow : readyFlow;
      final int step = flow.indexOf(o.status);
      final DateTime? dueDate = o.dueDate;
      return [
        Wrap(
          spacing: 6,
          children: [
            Tag(o.status, statusColor(o.status)),
            Tag(o.payStatus, payColor(o)),
          ],
        ),
        const SizedBox(height: 8),
        if (o.isOpen && step >= 0 && step < flow.length - 1)
          FilledButton(
            onPressed: () => _next(context, flow[step + 1]),
            child: Text('Mark as ${flow[step + 1]}'),
          ),
        const Heading('Items'),
        if (o.isCustom) ValueRow(o.customNote, rupees(o.customPrice)),
        if (dueDate != null) ValueRow('Due date', dateText(dueDate)),
        for (final OrderLine l in o.lines) _line(context, l),
        const Heading('Money'),
        if (o.discountUsed > 0)
          ValueRow('Discount', '-${rupees(o.discountUsed)}'),
        if (o.shipCharged > 0)
          ValueRow('Delivery charge', rupees(o.shipCharged)),
        ValueRow('Total', rupees(o.total), strong: true),
        for (final Payment p in o.payments)
          ValueRow(
            '${dateText(p.date)}  ${p.amount < 0 ? 'Refund, ' : ''}${p.method}',
            rupees(p.amount),
          ),
        if (o.due > 0) ...[
          ValueRow('Balance due', rupees(o.due), strong: true),
          FilledButton.tonal(
            onPressed: () => _pay(context, false),
            child: const Text('Add payment'),
          ),
        ],
        if (o.due < 0) ...[
          ValueRow('Refund due', rupees(-o.due), strong: true),
          if (store.isOwner)
            FilledButton.tonal(
              onPressed: () => _pay(context, true),
              child: const Text('Record refund'),
            ),
        ],
        if (store.isOwner) ...[
          const Heading('Profit (owners only)'),
          ValueRow('Item cost', rupees(o.cost)),
          ValueRow('Courier paid', rupees(o.shipPaid)),
          ValueRow('Profit', rupees(o.profit), strong: true),
          if (o.isCustom)
            TextButton(
              onPressed: () => _customCost(context),
              child: const Text('Enter making cost'),
            ),
        ],
        const Heading('Customer and delivery'),
        ValueRow('Name', o.customer.name),
        if (o.customer.phone.isNotEmpty) ValueRow('Phone', o.customer.phone),
        if (o.customer.instagram.isNotEmpty)
          ValueRow('Instagram', o.customer.instagram),
        if (o.customer.address.isNotEmpty)
          ValueRow('Address', o.customer.address),
        if (o.courier.isNotEmpty) ValueRow('Courier', o.courier),
        if (o.tracking.isNotEmpty) ValueRow('Tracking no.', o.tracking),
        if (o.returnNote.isNotEmpty) ValueRow('Return reason', o.returnNote),
        ValueRow('Source', o.source),
        ValueRow('Added', '${dateText(o.date)}, by ${o.by}'),
        const SizedBox(height: 12),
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
            onPressed: () async {
              final bool ok = await confirm(
                context,
                'Cancel this order?',
                'The pieces go back into stock. Any money received will show '
                    'as refund due.',
                'Cancel order',
              );
              if (ok) store.cancelOrder(o);
            },
            child: const Text('Cancel order'),
          ),
      ];
    },
  );

  Widget _line(BuildContext context, OrderLine l) {
    final List<String> notes = [
      '${l.qty} x ${rupees(l.price)}',
      if (l.isReplacement) 'sent in exchange',
      if (l.returnedGood > 0) '${l.returnedGood} returned to stock',
      if (l.returnedDamaged > 0) '${l.returnedDamaged} returned damaged',
    ];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: ProductPicture(l.product),
      title: Text(l.title),
      subtitle: Text(notes.join(', ')),
      trailing: store.isOwner && order.status == 'Delivered' && l.kept > 0
          ? TextButton(
              onPressed: () => openPage<void>(context, ReturnPage(order, l)),
              child: const Text('Return'),
            )
          : null,
    );
  }

  Future<void> _pay(BuildContext context, bool refund) async {
    final int limit = order.due.abs();
    final PaymentEntry? e = await askPayment(
      context,
      refund ? 'Record refund' : 'Add payment',
      limit,
    );
    if (e == null) return;
    if (e.amount > limit) {
      if (context.mounted) {
        showNote(context, 'Amount is more than ${rupees(limit)}');
      }
      return;
    }
    store.addPayment(order, e.method, refund ? -e.amount : e.amount);
  }

  Future<void> _customCost(BuildContext context) async {
    final PaymentEntry? e = await askPayment(
      context,
      'Making cost',
      order.customCost,
      methods: const [],
    );
    if (e == null) return;
    order.customCost = e.amount;
    store.changed();
  }

  Future<void> _next(BuildContext context, String status) async {
    if (status == 'Shipped' && order.source != 'Home') {
      await openPage<void>(context, ShipPage(order));
      return;
    }
    order.status = status;
    store.changed();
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

  void _save() {
    final ShopOrder o = widget.order;
    o.courier = _courier.text.trim();
    o.tracking = _tracking.text.trim();
    // Added up, so an exchange counts both parcels.
    o.shipPaid += numberOf(_cost);
    o.status = 'Shipped';
    store.changed();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Ship order #${widget.order.number}')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Field('Courier name', _courier),
          Field('Tracking number', _tracking),
          Field('Amount paid to courier', _cost, money: true),
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: const Text('Mark as Shipped')),
        ],
      ),
    ),
  );
}

class ReturnPage extends StatefulWidget {
  const ReturnPage(this.order, this.line, {super.key});
  final ShopOrder order;
  final OrderLine line;

  @override
  State<ReturnPage> createState() => _ReturnPageState();
}

class _ReturnPageState extends State<ReturnPage> {
  int _qty = 1;
  String _condition = 'Can be sold again';
  String _reason = returnReasons.first;
  PickedItem? _swap;

  Future<void> _pickSwap() async {
    final PickedItem? p = await pickItem(context);
    if (p != null && mounted) setState(() => _swap = p);
  }

  void _save() {
    final String problem = store.returnItem(
      widget.order,
      widget.line,
      qty: _qty,
      resaleable: _condition == 'Can be sold again',
      reason: _reason,
      replacement: _swap?.toLine(_qty, isReplacement: true),
    );
    if (problem.isNotEmpty) {
      showNote(context, problem);
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final PickedItem? swap = _swap;
    return Scaffold(
      appBar: AppBar(title: const Text('Return or exchange')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              widget.line.title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Row(
              children: [
                const Expanded(child: Text('Pieces coming back')),
                QtyStepper(
                  value: _qty,
                  onChanged: (q) {
                    if (q >= 1 && q <= widget.line.kept) {
                      setState(() => _qty = q);
                    }
                  },
                ),
              ],
            ),
            const Heading('Condition'),
            Choice(
              options: const ['Can be sold again', 'Damaged'],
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
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: ProductPicture(swap.product),
                title: Text(swap.toLine(1).title),
                subtitle: Text('$_qty x ${rupees(swap.product.price)}'),
                trailing: IconButton(
                  tooltip: 'Remove',
                  onPressed: () => setState(() => _swap = null),
                  icon: const Icon(Icons.close),
                ),
              ),
            OutlinedButton(
              onPressed: _pickSwap,
              child: Text(
                swap == null ? 'Choose replacement item' : 'Change item',
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'After saving, the order shows the amount to refund or collect. '
              'The delivery charge is not refunded.',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _save,
              child: Text(swap == null ? 'Save return' : 'Save exchange'),
            ),
          ],
        ),
      ),
    );
  }
}
