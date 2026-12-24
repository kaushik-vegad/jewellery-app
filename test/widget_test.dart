import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_jewellery/data.dart';
import 'package:my_jewellery/main.dart';
import 'package:my_jewellery/sync.dart';
import 'package:my_jewellery/widgets.dart';

/// Stands in for the online database, with the same rules as setup.sql.
class FakeServer {
  final Map<String, RemoteRecord> rows = {};
  int clock = 0;
}

class FakeRemote extends Remote {
  FakeRemote(this.server, this.role) : super('http://test', 'key');
  final FakeServer server;
  final String role;
  bool offline = false;

  static const Set<String> _shared = {
    'shop', 'product', 'stock', 'photo', 'customer', 'order', 'counter', //
  };

  @override
  Future<AppUser> signIn(String email, String password) async =>
      AppUser(email, role);

  @override
  Future<List<RemoteRecord>> fetch(String cursor) async => [
    for (final RemoteRecord r in server.rows.values)
      if (r.updatedAt.compareTo(cursor) >= 0 &&
          (role == 'owner' || _shared.contains(r.key.split('/').first)))
        r,
  ];

  @override
  Future<void> save(List<Json> changes) async {
    if (offline) throw const RemoteProblem('No internet.', offline: true);
    for (final Json c in changes) {
      final int now = server.rows['${c['kind']}/${c['id']}']?.version ?? 0;
      if (now != c['version']) throw const SaveConflict();
    }
    for (final Json c in changes) {
      final String key = '${c['kind']}/${c['id']}';
      server.rows[key] = RemoteRecord(
        key,
        (c['version'] as int) + 1,
        (++server.clock).toString().padLeft(8, '0'),
        jsonDecode(jsonEncode(c['data'])) as Json,
      );
    }
  }
}

void main() {
  late Store s;
  late Product ring;
  late Product chain;
  late Product combo;
  final Customer c = Customer(name: 'Test');

  OrderLine line(Product p, int qty, {bool swap = false}) => OrderLine(
    product: p,
    variant: p.isCombo ? null : 0,
    qty: qty,
    price: p.price,
    isReplacement: swap,
  );

  setUp(() {
    s = Store()..user = const AppUser('Owner', 'owner');
    ring = Product(
      name: 'Ring',
      code: 'R-01',
      category: 'Ring',
      price: 200,
      cost: 80,
      variants: [Variant('Standard', 5)],
    );
    chain = Product(
      name: 'Chain',
      code: 'N-01',
      category: 'Necklace',
      price: 500,
      cost: 200,
      variants: [Variant('Standard', 3)],
    );
    combo = Product(
      name: 'Set',
      code: 'S-01',
      category: setCategory,
      price: 650,
      parts: [ComboPart(ring, 0, 2), ComboPart(chain, 0, 1)],
    );
    [ring, chain, combo].forEach(s.products.add);
  });

  test('rupees use Indian grouping', () {
    expect(rupees(1234567), '₹12,34,567');
    expect(rupees(999), '₹999');
    expect(rupees(-1500), '-₹1,500');
  });

  test('order reduces stock and cancelling restores it', () {
    s.addOrder(customer: c, source: 'Instagram', lines: [line(ring, 2)]);
    expect(ring.stock, 3);
    s.cancelOrder(s.orders.first);
    expect(ring.stock, 5);
    expect(s.orders.first.total, 0);
  });

  test('combo uses its pieces and cannot oversell', () {
    expect(combo.stock, 2);
    final String problem = s.addOrder(
      customer: c,
      source: 'Home',
      lines: [line(combo, 2), line(ring, 2)],
    );
    expect(problem, isNotEmpty);
    expect(ring.stock, 5);
    s.addOrder(customer: c, source: 'Home', lines: [line(combo, 1)]);
    expect(ring.stock, 3);
    expect(chain.stock, 2);
    expect(s.orders.first.cost, 360);
  });

  test('advance then balance', () {
    s.addOrder(
      customer: c,
      source: 'WhatsApp',
      isCustom: true,
      customNote: 'Pendant',
      customPrice: 1200,
      paidNow: 500,
    );
    final ShopOrder o = s.orders.first;
    expect(o.due, 700);
    expect(o.payStatus, 'Part-paid');
    expect(s.addPayment(o, 'UPI', 701), isNotEmpty);
    s.addPayment(o, 'UPI', 700);
    expect(o.payStatus, 'Paid');
  });

  test('exchange shows the price difference', () {
    s.addOrder(customer: c, source: 'Home', lines: [line(ring, 1)], paidNow: 200);
    final ShopOrder o = s.orders.first;
    s.returnItem(
      o,
      0,
      qty: 1,
      resaleable: true,
      reason: 'Other',
      replacement: line(chain, 1, swap: true),
    );
    expect(ring.stock, 5);
    expect(chain.stock, 2);
    expect(o.due, 300);
  });

  test('damaged return is a loss and refund is due', () {
    s.addOrder(
      customer: c,
      source: 'Home',
      lines: [line(ring, 2)],
      discount: 40,
      paidNow: 360,
    );
    final ShopOrder o = s.orders.first;
    s.returnItem(o, 0, qty: 1, resaleable: false, reason: 'Other');
    expect(ring.stock, 3);
    expect(o.total, 180);
    expect(o.due, -180);
    expect(o.profit, 20);
  });

  test('purchase adds stock, new items, codes and average cost', () {
    final NewItem moon = NewItem('Moon', 'Necklace', 'Imitation', 299);
    final String problem = s.addPurchase(
      supplierName: 'A',
      bill: 'B-778',
      drafts: [
        BuyDraft(product: ring, variant: 0, qty: 5, unitCost: 100, code: 'X1'),
        BuyDraft(
          product: ring,
          variantName: 'Size 9',
          qty: 1,
          unitCost: 100,
        ),
        BuyDraft(newItem: moon, variantName: 'Gold', qty: 2, unitCost: 100),
        BuyDraft(newItem: moon, variantName: 'Silver', qty: 2, unitCost: 100),
      ],
      transport: 100,
    );
    expect(problem, '');
    expect(ring.stock, 11);
    expect(ring.variants.last.name, 'Size 9');
    expect(ring.codeOf(1), 'R-01-2');
    final Product made = s.search('moon').single;
    expect(made.code, 'N-02');
    expect(made.stock, 4);
    expect(made.cost, 110);
    expect(s.search('x1').single, ring);
    expect(s.search('b-778').length, 2);
    expect(s.purchases.first.due, 1100);
  });

  test('new categories get their own code start', () {
    expect(s.addCategory('Waist Belt'), '');
    expect(s.newCode('Waist Belt'), 'WA-01');
    expect(s.addCategory('ring'), isNotEmpty);
    expect(s.removeCategory('Ring'), isNotEmpty);
  });

  test('two phones share stock, and an oversell is refused', () async {
    final FakeServer server = FakeServer();
    final Store a = Store(remote: FakeRemote(server, 'owner'));
    final Store b = Store(remote: FakeRemote(server, 'owner'));
    expect(await a.signIn('A', ''), '');
    expect(await b.signIn('B', ''), '');
    String add() => a.saveProduct(
      name: 'Ring',
      category: 'Ring',
      type: 'Imitation',
      price: 200,
      cost: 80,
      variants: [Variant('Standard', 2)],
    );
    expect(await a.commit(add), '');
    await b.sync();
    final Product onA = a.products.first;
    final Product onB = b.products.first;
    expect(onB.stock, 2);
    expect(onB.cost, 80);

    // Phone A sells one. Phone B has not heard of it and sells one too.
    expect(
      await a.commit(
        () => a.addOrder(
          customer: Customer(name: 'P'),
          source: 'Home',
          lines: [line(onA, 1)],
        ),
      ),
      '',
    );
    final Customer q = Customer(name: 'Q');
    String sellOnB() =>
        b.addOrder(customer: q, source: 'Home', lines: [line(onB, 1)]);
    expect(await b.commit(sellOnB), '');
    expect(onB.stock, 0);
    expect(b.orders.map((o) => o.number), [102, 101]);
    expect(b.customers.length, 2);

    // Nothing is left, and the refused order changes nothing.
    expect(await b.commit(sellOnB), contains('Not enough stock'));
    expect(b.orders.length, 2);
    await a.sync();
    expect(onA.stock, 0);
    expect(a.orders.length, 2);
  });

  test('a failed save is undone', () async {
    final FakeRemote remote = FakeRemote(FakeServer(), 'owner');
    final Store a = Store(remote: remote);
    await a.signIn('A', '');
    remote.offline = true;
    final String problem = await a.commit(() => a.addExpense('Ads', 500, ''));
    expect(problem, 'No internet.');
    expect(a.expenses.isEmpty, true);
    remote.offline = false;
    expect(await a.commit(() => a.addExpense('Ads', 500, '')), '');
    expect(a.expenses.length, 1);
  });

  test('helper sees no cost, and the owner phone adds it later', () async {
    final FakeServer server = FakeServer();
    final Store owner = Store(remote: FakeRemote(server, 'owner'));
    final Store helper = Store(remote: FakeRemote(server, 'helper'));
    await owner.signIn('A', '');
    await owner.commit(
      () => owner.saveProduct(
        name: 'Ring',
        category: 'Ring',
        type: 'Imitation',
        price: 200,
        cost: 80,
        variants: [Variant('Standard', 5)],
      ),
    );
    await helper.signIn('H', '');
    final Product p = helper.products.first;
    expect(p.cost, null);
    await helper.commit(
      () => helper.addOrder(
        customer: Customer(name: 'P'),
        source: 'Home',
        lines: [line(p, 1)],
      ),
    );
    await owner.sync();
    expect(owner.orders.first.profit, 120);
    expect(server.rows.containsKey('ordercost/101'), true);
  });

  testWidgets('every main page opens on a small phone', (tester) async {
    tester.view.physicalSize = const Size(360, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    store = Store();
    await store.start();
    await tester.pumpWidget(const JewelleryApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open as owner'));
    await tester.pumpAndSettle();
    expect(find.text("Today's sales"), findsOneWidget);
    for (final String page in [
      'Add purchase',
      'Add product',
      'Add expense',
      'See reports',
      'New order',
    ]) {
      await tester.tap(find.text(page).first);
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    for (final String tab in ['Orders', 'Stock', 'Customers', 'More']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
    }
    expect(find.text('Reports'), findsOneWidget);
    for (final String page in ['Purchases', 'Expenses', 'Categories']) {
      await tester.tap(find.text(page).last);
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('helper does not see reports', (tester) async {
    store = Store();
    await store.start();
    store.useTrialRole('helper');
    await tester.pumpWidget(const JewelleryApp());
    await tester.pumpAndSettle();
    expect(find.text("Today's sales"), findsNothing);
    await tester.tap(find.text('More').last);
    await tester.pumpAndSettle();
    expect(find.text('Reports'), findsNothing);
  });
}
