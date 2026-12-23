// All business data and calculations. No screens in this file.
// Step 1: data lives in memory. Step 2 replaces this with the online database.
import 'package:flutter/foundation.dart';

/// Change the shop name here.
const String shopName = 'My Jewellery';

const List<String> categories = [
  'Earrings',
  'Necklace',
  'Ring',
  'Bangles',
  'Set',
  'Other',
];
const List<String> itemTypes = ['Imitation', 'Anti-tarnish'];
const List<String> sources = ['Instagram', 'WhatsApp', 'Home', 'Exhibition'];
const List<String> payMethods = ['UPI', 'Cash', 'Bank', 'COD'];
const List<String> expenseTypes = [
  'Packaging',
  'Ads',
  'Courier (other)',
  'Travel',
  'Other',
];
const List<String> adjustReasons = ['Damaged', 'Lost', 'Gift', 'Count mistake'];
const List<String> returnReasons = [
  'Did not like it',
  'Wrong item or size',
  'Damaged on arrival',
  'Other',
];

// ---------- Formatting ----------

/// 123456 -> ₹1,23,456 (Indian grouping).
String rupees(num value) {
  final int n = value.round();
  String s = n.abs().toString();
  if (s.length > 3) {
    final String last = s.substring(s.length - 3);
    String rest = s.substring(0, s.length - 3);
    final List<String> parts = [];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    s = '${parts.join(',')},$last';
  }
  return '${n < 0 ? '-' : ''}₹$s';
}

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String dateText(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

// ---------- Records ----------

enum Role { owner, helper }

class AppUser {
  const AppUser(this.name, this.role);
  final String name;
  final Role role;
  bool get isOwner => role == Role.owner;
}

const List<AppUser> trialUsers = [
  AppUser('Owner 1', Role.owner),
  AppUser('Owner 2', Role.owner),
  AppUser('Helper', Role.helper),
];

class Variant {
  Variant(this.name, this.stock);
  String name;
  int stock;
}

class ComboPart {
  ComboPart(this.product, this.variant, this.qty);
  final Product product;
  final Variant variant;
  final int qty;
}

class Product {
  Product({
    required this.name,
    required this.code,
    required this.category,
    required this.type,
    required this.price,
    this.cost = 0,
    this.lowLimit = 2,
    List<Variant>? variants,
    List<ComboPart>? parts,
  }) : variants = variants ?? [],
       parts = parts ?? [];

  String name;
  String code;
  String category;
  String type;
  int price;
  double cost;
  int lowLimit;
  final List<Variant> variants;
  final List<ComboPart> parts;

  bool get isCombo => parts.isNotEmpty;

  /// For a combo: how many full sets can be made from the pieces in stock.
  int get stock {
    if (!isCombo) return variants.fold<int>(0, (s, v) => s + v.stock);
    return parts
        .map((p) => p.variant.stock ~/ p.qty)
        .reduce((a, b) => a < b ? a : b);
  }

  double get unitCost => isCombo
      ? parts.fold<double>(0, (s, p) => s + p.product.cost * p.qty)
      : cost;

  bool get isLow => stock <= lowLimit;
}

class Customer {
  Customer({
    required this.name,
    this.phone = '',
    this.instagram = '',
    this.address = '',
  });
  String name;
  String phone;
  String instagram;
  String address;
}

class OrderLine {
  OrderLine({
    required this.product,
    this.variant,
    required this.qty,
    required this.price,
    required this.cost,
    this.isReplacement = false,
  });

  final Product product;
  final Variant? variant; // null for a combo
  int qty;
  final int price;
  final double cost;
  final bool isReplacement;
  int returnedGood = 0;
  int returnedDamaged = 0;

  int get kept => qty - returnedGood - returnedDamaged;

  String get title {
    final Variant? v = variant;
    return v == null || v.name == 'Standard'
        ? product.name
        : '${product.name} (${v.name})';
  }
}

class Payment {
  Payment(this.date, this.method, this.amount, this.by);
  final DateTime date;
  final String method;
  final int amount; // negative = refund
  final String by;
}

const List<String> readyFlow = ['New', 'Packed', 'Shipped', 'Delivered'];
const List<String> customFlow = [
  'New',
  'Making',
  'Ready',
  'Packed',
  'Shipped',
  'Delivered',
];

class ShopOrder {
  ShopOrder({
    required this.number,
    required this.date,
    required this.customer,
    required this.source,
    required this.by,
    required this.status,
    List<OrderLine>? lines,
    this.discount = 0,
    this.shipCharged = 0,
    this.isCustom = false,
    this.customNote = '',
    this.customPrice = 0,
    this.customCost = 0,
    this.dueDate,
  }) : lines = lines ?? [];

  final int number;
  final DateTime date;
  final Customer customer;
  final String source;
  final String by;
  String status;
  final List<OrderLine> lines;
  final int discount;
  final int shipCharged;
  final bool isCustom;
  final String customNote;
  final int customPrice;
  int customCost;
  final DateTime? dueDate;

  int shipPaid = 0;
  String courier = '';
  String tracking = '';
  String returnNote = '';
  final List<Payment> payments = [];

  bool get cancelled => status == 'Cancelled';
  bool get isOpen =>
      !const ['Delivered', 'Cancelled', 'Returned'].contains(status);

  int get itemsTotal => isCustom
      ? customPrice
      : lines.fold<int>(0, (s, l) => s + l.price * l.kept);

  /// If some pieces come back, their share of the discount goes away too.
  int get discountUsed {
    if (isCustom) return discount;
    int before = 0;
    int now = 0;
    for (final OrderLine l in lines.where((l) => !l.isReplacement)) {
      before += l.price * l.qty;
      now += l.price * l.kept;
    }
    return before == 0 ? 0 : (discount * now / before).round();
  }

  int get total => cancelled ? 0 : itemsTotal - discountUsed + shipCharged;
  int get paid => payments.fold<int>(0, (s, p) => s + p.amount);

  /// More than 0: customer owes money. Less than 0: refund is due.
  int get due => total - paid;

  String get payStatus {
    if (due < 0) return 'Refund due';
    if (due > 0) return paid > 0 ? 'Part-paid' : 'Pending';
    if (total == 0) return paymentsWereMade ? 'Refunded' : 'Nothing due';
    return 'Paid';
  }

  bool get paymentsWereMade => payments.isNotEmpty;

  double get cost {
    if (isCustom) return customCost.toDouble();
    return lines.fold<double>(
      0,
      (s, l) =>
          s + l.cost * (cancelled ? l.returnedDamaged : l.qty - l.returnedGood),
    );
  }

  double get profit => total - cost - shipPaid;

  String get summary => isCustom
      ? 'Custom: $customNote'
      : lines.map((l) => '${l.title} x${l.qty}').join(', ');
}

class Supplier {
  Supplier(this.name, this.phone);
  String name;
  String phone;
}

class PurchaseLine {
  PurchaseLine(this.product, this.variant, this.qty, this.unitCost);
  final Product product;
  final Variant variant;
  final int qty;
  final int unitCost;
  int get value => qty * unitCost;
}

class Purchase {
  Purchase({
    required this.date,
    required this.supplier,
    required this.lines,
    required this.transport,
    required this.paid,
    required this.by,
  });
  final DateTime date;
  final Supplier supplier;
  final List<PurchaseLine> lines;
  final int transport;
  int paid;
  final String by;

  int get itemsTotal => lines.fold<int>(0, (s, l) => s + l.value);
  int get total => itemsTotal + transport;
  int get due => total - paid;
}

class Expense {
  Expense(this.date, this.type, this.amount, this.note, this.by);
  final DateTime date;
  final String type;
  final int amount;
  final String note;
  final String by;
}

class StockChange {
  StockChange(this.date, this.item, this.qty, this.reason, this.value, this.by);
  final DateTime date;
  final String item;
  final int qty;
  final String reason;
  final double value; // cost of pieces lost
  final String by;
}

// ---------- Report ----------

class Report {
  int orderCount = 0;
  int sales = 0;
  double itemCost = 0;
  int courierPaid = 0;
  int expenses = 0;
  double stockLoss = 0;
  final Map<String, int> bySource = {};
  final Map<Product, int> sold = {};
  double get profit => sales - itemCost - courierPaid - expenses - stockLoss;
}

// ---------- Store ----------

class Store extends ChangeNotifier {
  Store({bool sample = true}) {
    if (sample) _loadSample();
  }

  AppUser? user;
  final List<Product> products = [];
  final List<Customer> customers = [];
  final List<ShopOrder> orders = [];
  final List<Supplier> suppliers = [];
  final List<Purchase> purchases = [];
  final List<Expense> expenses = [];
  final List<StockChange> stockChanges = [];
  int _nextOrder = 101;

  bool get isOwner => user?.isOwner ?? false;
  String get userName => user?.name ?? 'Owner 1';

  void setUser(AppUser? u) {
    user = u;
    notifyListeners();
  }

  void changed() => notifyListeners();

  // --- Stock ---

  /// Pieces needed for these lines. Combos are opened into their pieces.
  Map<Variant, int> _pieces(Product p, Variant? v, int qty) {
    if (p.isCombo) {
      final Map<Variant, int> m = {};
      for (final ComboPart part in p.parts) {
        m[part.variant] = (m[part.variant] ?? 0) + part.qty * qty;
      }
      return m;
    }
    return {v ?? p.variants.first: qty};
  }

  /// Empty text means there is enough stock.
  String stockProblem(List<OrderLine> lines) {
    final Map<Variant, int> need = {};
    for (final OrderLine l in lines) {
      _pieces(l.product, l.variant, l.qty).forEach((v, q) {
        need[v] = (need[v] ?? 0) + q;
      });
    }
    for (final MapEntry<Variant, int> e in need.entries) {
      if (e.key.stock < e.value) {
        final Product owner = products.firstWhere(
          (p) => p.variants.contains(e.key),
        );
        return 'Not enough stock: ${owner.name} (${e.key.name}) has '
            '${e.key.stock}, order needs ${e.value}';
      }
    }
    return '';
  }

  void _move(Product p, Variant? v, int qty) {
    _pieces(p, v, qty).forEach((piece, q) => piece.stock += q);
  }

  void adjustStock(Product p, Variant v, int change, String reason) {
    if (change == 0 || v.stock + change < 0) return;
    v.stock += change;
    final bool isLoss = change < 0 && reason != 'Count mistake';
    stockChanges.insert(
      0,
      StockChange(
        DateTime.now(),
        '${p.name} (${v.name})',
        change,
        reason,
        isLoss ? p.cost * -change : 0,
        userName,
      ),
    );
    notifyListeners();
  }

  // --- Orders ---

  /// Saves the order and reduces stock. Returns the problem text, or ''.
  String addOrder({
    required Customer customer,
    required String source,
    List<OrderLine> lines = const [],
    int discount = 0,
    int shipCharged = 0,
    int paidNow = 0,
    String payMethod = 'UPI',
    bool isCustom = false,
    String customNote = '',
    int customPrice = 0,
    DateTime? dueDate,
    DateTime? date,
  }) {
    final String problem = stockProblem(lines);
    if (problem.isNotEmpty) return problem;
    if (!customers.contains(customer)) customers.add(customer);
    final DateTime when = date ?? DateTime.now();
    final ShopOrder o = ShopOrder(
      number: _nextOrder++,
      date: when,
      customer: customer,
      source: source,
      by: userName,
      status: source == 'Home' && !isCustom ? 'Delivered' : 'New',
      lines: List<OrderLine>.of(lines),
      discount: discount,
      shipCharged: shipCharged,
      isCustom: isCustom,
      customNote: customNote,
      customPrice: customPrice,
      dueDate: dueDate,
    );
    for (final OrderLine l in lines) {
      _move(l.product, l.variant, -l.qty);
    }
    if (paidNow > 0) {
      o.payments.add(Payment(when, payMethod, paidNow, userName));
    }
    orders.insert(0, o);
    notifyListeners();
    return '';
  }

  void addPayment(ShopOrder o, String method, int amount) {
    o.payments.add(Payment(DateTime.now(), method, amount, userName));
    notifyListeners();
  }

  void cancelOrder(ShopOrder o) {
    if (!o.isOpen) return;
    for (final OrderLine l in o.lines) {
      _move(l.product, l.variant, l.kept);
    }
    o.status = 'Cancelled';
    notifyListeners();
  }

  /// Takes back [qty] pieces. A replacement makes it an exchange.
  /// Returns the problem text, or ''.
  String returnItem(
    ShopOrder o,
    OrderLine line, {
    required int qty,
    required bool resaleable,
    required String reason,
    OrderLine? replacement,
  }) {
    if (qty < 1 || qty > line.kept) return 'Check the quantity';
    // A good piece goes back first, so it can also be the replacement.
    if (resaleable) _move(line.product, line.variant, qty);
    if (replacement != null) {
      final String problem = stockProblem([replacement]);
      if (problem.isNotEmpty) {
        if (resaleable) _move(line.product, line.variant, -qty);
        return problem;
      }
      _move(replacement.product, replacement.variant, -replacement.qty);
      o.lines.add(replacement);
    }
    if (resaleable) {
      line.returnedGood += qty;
    } else {
      line.returnedDamaged += qty;
    }
    o.returnNote = reason;
    if (o.lines.every((l) => l.kept == 0)) {
      o.status = 'Returned';
    } else if (replacement != null && o.source != 'Home') {
      o.status = 'New'; // the new piece still has to be sent
    }
    notifyListeners();
    return '';
  }

  // --- Purchases ---

  void addPurchase(Purchase p) {
    if (!suppliers.contains(p.supplier)) suppliers.add(p.supplier);
    final int value = p.itemsTotal;
    final int pieces = p.lines.fold<int>(0, (s, l) => s + l.qty);
    for (final PurchaseLine l in p.lines) {
      // Transport is shared by value, or by pieces if every cost is zero.
      final double share = value > 0
          ? p.transport * l.value / value
          : p.transport * l.qty / pieces;
      final double lineCost = l.value + share;
      final int old = l.product.stock;
      l.product.cost =
          (old * l.product.cost + lineCost) / (old + l.qty); // average cost
      l.variant.stock += l.qty;
    }
    purchases.insert(0, p);
    notifyListeners();
  }

  void paySupplier(Purchase p, int amount) {
    p.paid += amount;
    notifyListeners();
  }

  void addExpense(Expense e) {
    expenses.insert(0, e);
    notifyListeners();
  }

  // --- Lists and totals ---

  List<ShopOrder> ordersOf(Customer c) =>
      orders.where((o) => identical(o.customer, c)).toList();

  int dueFrom(Customer c) =>
      ordersOf(c).fold<int>(0, (s, o) => s + (o.due > 0 ? o.due : 0));

  int get totalDue => orders.fold<int>(0, (s, o) => s + (o.due > 0 ? o.due : 0));

  List<Product> get lowStock => products.where((p) => p.isLow).toList();

  double get stockValue => products
      .where((p) => !p.isCombo)
      .fold<double>(0, (s, p) => s + p.cost * p.stock);

  /// Both dates are included.
  Report report(DateTime from, DateTime to) {
    final DateTime start = dayOf(from);
    final DateTime end = DateTime(to.year, to.month, to.day + 1);
    bool inside(DateTime d) => !d.isBefore(start) && d.isBefore(end);
    final Report r = Report();
    for (final ShopOrder o in orders.where((o) => inside(o.date))) {
      r.itemCost += o.cost;
      r.courierPaid += o.shipPaid;
      if (o.cancelled) continue;
      r.orderCount++;
      r.sales += o.total;
      r.bySource[o.source] = (r.bySource[o.source] ?? 0) + o.total;
      for (final OrderLine l in o.lines.where((l) => l.kept > 0)) {
        r.sold[l.product] = (r.sold[l.product] ?? 0) + l.kept;
      }
    }
    for (final Expense e in expenses.where((e) => inside(e.date))) {
      r.expenses += e.amount;
    }
    for (final StockChange c in stockChanges.where((c) => inside(c.date))) {
      r.stockLoss += c.value;
    }
    return r;
  }

  /// In stock, but nothing sold in the last 30 days.
  List<Product> get slowStock {
    final DateTime now = DateTime.now();
    final Set<Product> sold = report(
      now.subtract(const Duration(days: 30)),
      now,
    ).sold.keys.toSet();
    for (final Product combo in sold.where((p) => p.isCombo).toList()) {
      sold.addAll(combo.parts.map((p) => p.product));
    }
    return products
        .where((p) => !p.isCombo && p.stock > 0 && !sold.contains(p))
        .toList();
  }

  /// Text she can paste into WhatsApp. The PDF bill comes in a later step.
  String billText(ShopOrder o) {
    final StringBuffer b = StringBuffer()
      ..writeln(shopName)
      ..writeln('Bill no. ${o.number}   ${dateText(o.date)}')
      ..writeln('Customer: ${o.customer.name}')
      ..writeln();
    if (o.isCustom) {
      b.writeln('${o.customNote}: ${rupees(o.customPrice)}');
    } else {
      for (final OrderLine l in o.lines.where((l) => l.kept > 0)) {
        b.writeln('${l.title} x ${l.kept}: ${rupees(l.price * l.kept)}');
      }
    }
    if (o.discountUsed > 0) b.writeln('Discount: -${rupees(o.discountUsed)}');
    if (o.shipCharged > 0) b.writeln('Delivery: ${rupees(o.shipCharged)}');
    b
      ..writeln('Total: ${rupees(o.total)}')
      ..writeln('Paid: ${rupees(o.paid)}');
    if (o.due > 0) b.writeln('Balance: ${rupees(o.due)}');
    if (o.due < 0) b.writeln('Refund due: ${rupees(-o.due)}');
    b
      ..writeln()
      ..write('Thank you for shopping with us!');
    return b.toString();
  }

  // --- Sample data ---

  void _loadSample() {
    DateTime ago(int days) => DateTime.now().subtract(Duration(days: days));
    Product add(
      String name,
      String code,
      String category,
      String type,
      double cost,
      int price,
      Map<String, int> stock,
    ) {
      final Product p = Product(
        name: name,
        code: code,
        category: category,
        type: type,
        cost: cost,
        price: price,
        variants: [
          for (final MapEntry<String, int> e in stock.entries)
            Variant(e.key, e.value),
        ],
      );
      products.add(p);
      return p;
    }

    final Product jhumka = add('Pearl Jhumka', 'E-01', 'Earrings', 'Imitation',
        110, 299, {'Gold': 9, 'Silver': 6});
    final Product hoops = add('Twist Hoops', 'E-02', 'Earrings', 'Anti-tarnish',
        140, 399, {'Standard': 12});
    final Product choker = add('Kundan Choker', 'N-01', 'Necklace', 'Imitation',
        320, 849, {'Green': 4, 'Maroon': 3});
    final Product chain = add('Layered Chain', 'N-02', 'Necklace',
        'Anti-tarnish', 210, 599, {'Standard': 8});
    final Product ring = add('Stone Ring', 'R-01', 'Ring', 'Anti-tarnish', 90,
        249, {'Size 6': 3, 'Size 7': 2, 'Size 8': 4});
    final Product bangles = add('Antique Bangles', 'B-01', 'Bangles',
        'Imitation', 180, 449, {'2.4': 2, '2.6': 1});
    add('Oxidised Nose Pin', 'O-01', 'Other', 'Imitation', 25, 79,
        {'Standard': 20});
    final Product combo = Product(
      name: 'Festive Set',
      code: 'S-01',
      category: 'Set',
      type: 'Imitation',
      price: 1049,
      lowLimit: 1,
      parts: [
        ComboPart(choker, choker.variants[0], 1),
        ComboPart(jhumka, jhumka.variants[0], 1),
      ],
    );
    products.add(combo);

    final Customer a = Customer(
      name: 'Asha (sample)',
      instagram: '@asha.sample',
      address: 'Sample address, Pune',
    );
    final Customer m = Customer(name: 'Meera (sample)', phone: '00000 00001');
    final Customer r = Customer(
      name: 'Riya (sample)',
      phone: '00000 00002',
      instagram: '@riya.sample',
    );
    customers.addAll([a, m, r]);

    OrderLine line(Product p, int variant, int qty) => OrderLine(
      product: p,
      variant: p.isCombo ? null : p.variants[variant],
      qty: qty,
      price: p.price,
      cost: p.unitCost,
    );

    addOrder(
      customer: r,
      source: 'Instagram',
      lines: [line(chain, 0, 1)],
      shipCharged: 60,
      paidNow: 659,
      date: ago(6),
    );
    orders.first
      ..status = 'Delivered'
      ..courier = 'Sample Courier'
      ..tracking = 'TRACK-001'
      ..shipPaid = 55;
    addOrder(
      customer: m,
      source: 'Home',
      lines: [line(bangles, 0, 1), line(hoops, 0, 1)],
      discount: 48,
      paidNow: 800,
      payMethod: 'Cash',
      date: ago(3),
    );
    addOrder(
      customer: r,
      source: 'WhatsApp',
      isCustom: true,
      customNote: 'Name pendant, gold finish',
      customPrice: 1200,
      paidNow: 500,
      dueDate: DateTime.now().add(const Duration(days: 5)),
      date: ago(2),
    );
    orders.first
      ..status = 'Making'
      ..customCost = 450;
    addOrder(
      customer: m,
      source: 'WhatsApp',
      lines: [line(ring, 1, 1)],
      shipCharged: 60,
      date: ago(1),
    );
    orders.first.status = 'Packed';
    addOrder(
      customer: a,
      source: 'Instagram',
      lines: [line(combo, 0, 1)],
      shipCharged: 60,
      paidNow: 1109,
    );

    final Supplier s = Supplier('Sample Wholesaler', '00000 00003');
    suppliers.add(s);
    // History only: these pieces are already in the stock counts above.
    purchases.add(
      Purchase(
        date: ago(12),
        supplier: s,
        lines: [
          PurchaseLine(hoops, hoops.variants[0], 10, 130),
          PurchaseLine(chain, chain.variants[0], 6, 200),
        ],
        transport: 160,
        paid: 2000,
        by: 'Owner 1',
      ),
    );
    expenses.add(Expense(ago(4), 'Packaging', 350, 'Boxes and pouches', 'Owner 1'));
  }
}
