import 'package:flutter_test/flutter_test.dart';
import 'package:my_jewellery/data.dart';
import 'package:my_jewellery/main.dart';

void main() {
  late Store s;
  late Product ring;
  late Product chain;
  late Product combo;
  final Customer c = Customer(name: 'Test');

  OrderLine line(Product p, int qty, {bool swap = false}) => OrderLine(
    product: p,
    variant: p.isCombo ? null : p.variants.first,
    qty: qty,
    price: p.price,
    cost: p.unitCost,
    isReplacement: swap,
  );

  setUp(() {
    s = Store(sample: false);
    ring = Product(
      name: 'Ring',
      code: 'R',
      category: 'Ring',
      type: 'Imitation',
      price: 200,
      cost: 80,
      variants: [Variant('Standard', 5)],
    );
    chain = Product(
      name: 'Chain',
      code: 'C',
      category: 'Necklace',
      type: 'Imitation',
      price: 500,
      cost: 200,
      variants: [Variant('Standard', 3)],
    );
    combo = Product(
      name: 'Set',
      code: 'S',
      category: 'Set',
      type: 'Imitation',
      price: 650,
      parts: [
        ComboPart(ring, ring.variants.first, 2),
        ComboPart(chain, chain.variants.first, 1),
      ],
    );
    s.products.addAll([ring, chain, combo]);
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
    s.addPayment(o, 'UPI', 700);
    expect(o.payStatus, 'Paid');
  });

  test('exchange shows the price difference', () {
    s.addOrder(
      customer: c,
      source: 'Home',
      lines: [line(ring, 1)],
      paidNow: 200,
    );
    final ShopOrder o = s.orders.first;
    s.returnItem(
      o,
      o.lines.first,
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
    s.returnItem(
      o,
      o.lines.first,
      qty: 1,
      resaleable: false,
      reason: 'Other',
    );
    expect(ring.stock, 3);
    expect(o.total, 180);
    expect(o.due, -180);
    expect(o.profit, 20);
  });

  test('purchase adds stock and averages cost with transport', () {
    s.addPurchase(
      Purchase(
        date: DateTime.now(),
        supplier: Supplier('A', ''),
        lines: [PurchaseLine(ring, ring.variants.first, 5, 100)],
        transport: 100,
        paid: 0,
        by: 'Owner 1',
      ),
    );
    expect(ring.stock, 10);
    expect(ring.cost, 100); // (5 x 80 + 5 x 120) / 10
  });

  testWidgets('helper does not see reports', (tester) async {
    await tester.pumpWidget(const JewelleryApp());
    await tester.tap(find.text('Open as Helper'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Reports'), findsNothing);
    expect(find.text('Switch user'), findsOneWidget);
  });
}
