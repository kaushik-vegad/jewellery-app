// All business data and calculations. No screens in this file.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'sync.dart';

/// Change the shop name here.
const String shopName = 'My Jewellery';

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

/// Sets have their own code start and are not in the category list.
const String setCategory = 'Set';

class ItemCategory {
  const ItemCategory(this.name, this.prefix);
  final String name;
  final String prefix;
}

const List<ItemCategory> startCategories = [
  ItemCategory('Earrings', 'E'),
  ItemCategory('Necklace', 'N'),
  ItemCategory('Ring', 'R'),
  ItemCategory('Bangles', 'B'),
  ItemCategory('Bracelet', 'BR'),
  ItemCategory('Mangalsutra', 'MS'),
  ItemCategory('Maang Tikka', 'MT'),
  ItemCategory('Nose Pin', 'NP'),
  ItemCategory('Anklet', 'AN'),
  ItemCategory('Pendant', 'PD'),
  ItemCategory('Chain', 'CH'),
  ItemCategory('Hair Accessory', 'HA'),
  ItemCategory('Brooch', 'BC'),
  ItemCategory('Other', 'O'),
];

typedef Json = Map<String, dynamic>;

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
const List<String> weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String dateText(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

final Random _random = Random.secure();

String newId() => List<String>.generate(
  16,
  (_) => _random.nextInt(16).toRadixString(16),
).join();

int _int(Object? v) => (v as num?)?.toInt() ?? 0;
String _text(Object? v) => v as String? ?? '';
List<dynamic> _list(Object? v) => v as List<dynamic>? ?? const [];
int _ms(DateTime d) => d.millisecondsSinceEpoch;
DateTime _date(Object? v) => DateTime.fromMillisecondsSinceEpoch(_int(v));

// ---------- Records ----------

/// A record with a fixed id. [loaded] is false while another record points to
/// it but it has not been downloaded yet.
abstract class Entity {
  Entity(String? id, {this.loaded = true}) : id = id ?? newId();
  final String id;
  bool loaded;
}

class Records<T extends Entity> extends Iterable<T> {
  Records(this._order);
  final int Function(T a, T b) _order;
  final Map<String, T> _all = {};
  List<T>? _sorted;

  @override
  Iterator<T> get iterator => (_sorted ??= _sort()).iterator;

  List<T> _sort() => _all.values.where((T e) => e.loaded).toList()..sort(_order);

  T? find(String id) => _all[id];
  T findOr(String id, T Function() make) => _all.putIfAbsent(id, make);
  void add(T e) {
    _all[e.id] = e;
    _sorted = null;
  }

  void remove(String id) {
    _all.remove(id);
    _sorted = null;
  }

  void clear() {
    _all.clear();
    _sorted = null;
  }

  void refresh() => _sorted = null;
}

class AppUser {
  const AppUser(this.name, this.role);
  final String name;
  final String role;
  bool get isOwner => role == 'owner';
}

class Variant {
  Variant(this.name, [this.stock = 0]);
  String name;
  int stock;
}

class ComboPart {
  ComboPart(this.product, this.index, this.qty);
  final Product product;
  final int index;
  final int qty;
  Variant get variant => product.variantAt(index);
}

class Product extends Entity {
  Product({
    String? id,
    super.loaded,
    DateTime? added,
    this.name = '',
    this.code = '',
    this.category = 'Other',
    this.type = 'Imitation',
    this.price = 0,
    this.cost,
    this.lowLimit = 2,
    List<Variant>? variants,
    List<ComboPart>? parts,
  }) : added = added ?? DateTime.now(),
       variants = variants ?? [],
       parts = parts ?? [],
       super(id);

  DateTime added;
  String name;
  String code;
  String category;
  String type;
  int price;

  /// Average cost with transport. Null on a helper's phone.
  double? cost;
  int lowLimit;
  final List<Variant> variants;
  final List<ComboPart> parts;

  /// Purchase codes from suppliers' bills and tags, newest first.
  final List<String> purchaseCodes = [];

  String _photo = '';
  Uint8List? _photoBytes;
  String get photo => _photo;
  set photo(String base64Text) {
    _photo = base64Text;
    _photoBytes = null;
  }

  Uint8List? get photoBytes =>
      _photo.isEmpty ? null : _photoBytes ??= base64Decode(_photo);

  bool get isCombo => parts.isNotEmpty;

  Variant variantAt(int i) {
    while (variants.length <= i) {
      variants.add(Variant('Standard'));
    }
    return variants[i];
  }

  /// Every colour or size has its own code: N-03-1, N-03-2.
  String codeOf(int i) =>
      variantAt(i).name == 'Standard' ? code : '$code-${i + 1}';

  /// For a combo: how many full sets can be made from the pieces in stock.
  int get stock {
    if (!isCombo) return variants.fold<int>(0, (s, v) => s + v.stock);
    return parts.map((p) => p.variant.stock ~/ p.qty).reduce(min);
  }

  double? get unitCost {
    if (!isCombo) return cost;
    double sum = 0;
    for (final ComboPart p in parts) {
      final double? c = p.product.cost;
      if (c == null) return null;
      sum += c * p.qty;
    }
    return sum;
  }

  bool get isLow => stock <= lowLimit;

  void addPurchaseCode(String text) {
    if (text.isEmpty) return;
    purchaseCodes
      ..remove(text)
      ..insert(0, text);
  }

  Json toJson() => {
    'name': name,
    'code': code,
    'cat': category,
    'type': type,
    'price': price,
    'low': lowLimit,
    'added': _ms(added),
    'v': [for (final Variant v in variants) v.name],
    'parts': [
      for (final ComboPart p in parts) [p.product.id, p.index, p.qty],
    ],
    'pcs': List<String>.of(purchaseCodes),
  };

  void load(Json j, Product Function(String id) product) {
    name = _text(j['name']);
    code = _text(j['code']);
    category = _text(j['cat']);
    type = _text(j['type']);
    price = _int(j['price']);
    lowLimit = _int(j['low']);
    added = _date(j['added']);
    final List<dynamic> names = _list(j['v']);
    for (int i = 0; i < names.length; i++) {
      variantAt(i).name = _text(names[i]);
    }
    if (variants.length > names.length) {
      variants.removeRange(names.length, variants.length);
    }
    parts
      ..clear()
      ..addAll(
        _list(j['parts']).map((dynamic p) {
          final List<dynamic> x = _list(p);
          return ComboPart(product(_text(x[0])), _int(x[1]), _int(x[2]));
        }),
      );
    purchaseCodes
      ..clear()
      ..addAll(_list(j['pcs']).map(_text));
  }
}

class Customer extends Entity {
  Customer({
    String? id,
    super.loaded,
    DateTime? added,
    this.name = '',
    this.phone = '',
    this.instagram = '',
    this.address = '',
  }) : added = added ?? DateTime.now(),
       super(id);
  DateTime added;
  String name;
  String phone;
  String instagram;
  String address;

  Json toJson() => {
    'name': name,
    'phone': phone,
    'insta': instagram,
    'addr': address,
    'added': _ms(added),
  };

  void load(Json j) {
    name = _text(j['name']);
    phone = _text(j['phone']);
    instagram = _text(j['insta']);
    address = _text(j['addr']);
    added = _date(j['added']);
  }
}

class OrderLine {
  OrderLine({
    required this.product,
    this.variant,
    required this.qty,
    required this.price,
    this.isReplacement = false,
    this.returnedGood = 0,
    this.returnedDamaged = 0,
  });

  final Product product;
  final int? variant; // null for a combo
  int qty;
  final int price;
  final bool isReplacement;
  int returnedGood;
  int returnedDamaged;

  int get kept => qty - returnedGood - returnedDamaged;

  OrderLine copy() => OrderLine(
    product: product,
    variant: variant,
    qty: qty,
    price: price,
    isReplacement: isReplacement,
  );

  String get title {
    final int? i = variant;
    final String v = i == null ? '' : product.variantAt(i).name;
    return v.isEmpty || v == 'Standard' ? product.name : '${product.name} ($v)';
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

class ShopOrder extends Entity {
  ShopOrder(this.number, this.customer, {super.loaded}) : super('$number');

  final int number;
  Customer customer;
  DateTime date = DateTime.now();
  String source = sources.first;
  String by = '';
  String status = 'New';
  final List<OrderLine> lines = [];
  int discount = 0;
  int shipCharged = 0;
  bool isCustom = false;
  String customNote = '';
  int customPrice = 0;
  DateTime? dueDate;
  int shipPaid = 0;
  String courier = '';
  String tracking = '';
  String returnNote = '';
  final List<Payment> payments = [];

  /// Owners only: cost of one piece for each line, and the making cost.
  final List<double?> costs = [];
  int makingCost = 0;

  List<String> get flow => isCustom ? customFlow : readyFlow;
  String? get nextStatus {
    final int i = flow.indexOf(status);
    return i < 0 || i + 1 >= flow.length ? null : flow[i + 1];
  }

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
    if (total > 0) return 'Paid';
    return payments.isEmpty ? 'Nothing due' : 'Refunded';
  }

  double get cost {
    if (isCustom) return makingCost.toDouble();
    double sum = 0;
    for (int i = 0; i < lines.length; i++) {
      final OrderLine l = lines[i];
      final double each = i < costs.length ? costs[i] ?? 0 : 0;
      sum += each * (cancelled ? l.returnedDamaged : l.qty - l.returnedGood);
    }
    return sum;
  }

  double get profit => total - cost - shipPaid;

  bool get needsCosts =>
      costs.length < lines.length || costs.any((c) => c == null);

  void fillCosts() {
    for (int i = 0; i < lines.length; i++) {
      final double? c = lines[i].product.unitCost;
      if (i >= costs.length) {
        costs.add(c);
      } else {
        costs[i] ??= c;
      }
    }
  }

  String get summary => isCustom
      ? 'Custom: $customNote'
      : lines.map((l) => '${l.title} x${l.qty}').join(', ');

  Json toJson() => {
    'date': _ms(date),
    'c': customer.id,
    'src': source,
    'by': by,
    'st': status,
    'lines': [
      for (final OrderLine l in lines)
        {
          'p': l.product.id,
          'v': l.variant,
          'q': l.qty,
          'pr': l.price,
          'rep': l.isReplacement,
          'good': l.returnedGood,
          'bad': l.returnedDamaged,
        },
    ],
    'disc': discount,
    'ship': shipCharged,
    'custom': isCustom,
    'note': customNote,
    'cprice': customPrice,
    'due': dueDate == null ? null : _ms(dueDate!),
    'shipPaid': shipPaid,
    'courier': courier,
    'track': tracking,
    'ret': returnNote,
    'pays': [
      for (final Payment p in payments) [_ms(p.date), p.method, p.amount, p.by],
    ],
  };

  void load(
    Json j,
    Product Function(String id) product,
    Customer Function(String id) findCustomer,
  ) {
    date = _date(j['date']);
    customer = findCustomer(_text(j['c']));
    source = _text(j['src']);
    by = _text(j['by']);
    status = _text(j['st']);
    lines
      ..clear()
      ..addAll(
        _list(j['lines']).map((dynamic x) {
          final Json l = x as Json;
          final Object? v = l['v'];
          return OrderLine(
            product: product(_text(l['p'])),
            variant: v == null ? null : _int(v),
            qty: _int(l['q']),
            price: _int(l['pr']),
            isReplacement: l['rep'] == true,
            returnedGood: _int(l['good']),
            returnedDamaged: _int(l['bad']),
          );
        }),
      );
    discount = _int(j['disc']);
    shipCharged = _int(j['ship']);
    isCustom = j['custom'] == true;
    customNote = _text(j['note']);
    customPrice = _int(j['cprice']);
    dueDate = j['due'] == null ? null : _date(j['due']);
    shipPaid = _int(j['shipPaid']);
    courier = _text(j['courier']);
    tracking = _text(j['track']);
    returnNote = _text(j['ret']);
    payments
      ..clear()
      ..addAll(
        _list(j['pays']).map((dynamic x) {
          final List<dynamic> p = _list(x);
          return Payment(_date(p[0]), _text(p[1]), _int(p[2]), _text(p[3]));
        }),
      );
  }

  Json costJson() => {'l': List<double?>.of(costs), 'm': makingCost};

  void loadCosts(Json j) {
    makingCost = _int(j['m']);
    costs
      ..clear()
      ..addAll(_list(j['l']).map((dynamic c) => (c as num?)?.toDouble()));
  }
}

class Supplier extends Entity {
  Supplier({String? id, super.loaded, this.name = '', this.phone = ''})
    : super(id);
  String name;
  String phone;
  Json toJson() => {'name': name, 'phone': phone};
  void load(Json j) {
    name = _text(j['name']);
    phone = _text(j['phone']);
  }
}

class PurchaseLine {
  PurchaseLine(this.product, this.variant, this.qty, this.unitCost, this.code);
  final Product product;
  final int variant;
  final int qty;
  final int unitCost;
  final String code;
  int get value => qty * unitCost;

  String get title {
    final String v = product.variantAt(variant).name;
    return v == 'Standard' ? product.name : '${product.name} ($v)';
  }
}

class Purchase extends Entity {
  Purchase(this.supplier, {String? id, super.loaded}) : super(id);
  Supplier supplier;
  DateTime date = DateTime.now();
  String bill = '';
  final List<PurchaseLine> lines = [];
  int transport = 0;
  int paid = 0;
  String by = '';

  int get itemsTotal => lines.fold<int>(0, (s, l) => s + l.value);
  int get total => itemsTotal + transport;
  int get due => total - paid;

  Json toJson() => {
    'date': _ms(date),
    's': supplier.id,
    'bill': bill,
    'lines': [
      for (final PurchaseLine l in lines)
        [l.product.id, l.variant, l.qty, l.unitCost, l.code],
    ],
    'trans': transport,
    'paid': paid,
    'by': by,
  };

  void load(
    Json j,
    Product Function(String id) product,
    Supplier Function(String id) findSupplier,
  ) {
    date = _date(j['date']);
    supplier = findSupplier(_text(j['s']));
    bill = _text(j['bill']);
    lines
      ..clear()
      ..addAll(
        _list(j['lines']).map((dynamic x) {
          final List<dynamic> l = _list(x);
          return PurchaseLine(
            product(_text(l[0])),
            _int(l[1]),
            _int(l[2]),
            _int(l[3]),
            _text(l[4]),
          );
        }),
      );
    transport = _int(j['trans']);
    paid = _int(j['paid']);
    by = _text(j['by']);
  }
}

class Expense extends Entity {
  Expense({
    String? id,
    super.loaded,
    DateTime? date,
    this.type = 'Other',
    this.amount = 0,
    this.note = '',
    this.by = '',
  }) : date = date ?? DateTime.now(),
       super(id);
  DateTime date;
  String type;
  int amount;
  String note;
  String by;

  Json toJson() => {
    'date': _ms(date),
    'type': type,
    'amt': amount,
    'note': note,
    'by': by,
  };
  void load(Json j) {
    date = _date(j['date']);
    type = _text(j['type']);
    amount = _int(j['amt']);
    note = _text(j['note']);
    by = _text(j['by']);
  }
}

class StockChange extends Entity {
  StockChange({
    String? id,
    super.loaded,
    DateTime? date,
    this.item = '',
    this.qty = 0,
    this.reason = '',
    this.value = 0,
    this.by = '',
  }) : date = date ?? DateTime.now(),
       super(id);
  DateTime date;
  String item;
  int qty;
  String reason;
  int value; // cost of pieces lost
  String by;

  Json toJson() => {
    'date': _ms(date),
    'item': item,
    'q': qty,
    'why': reason,
    'val': value,
    'by': by,
  };
  void load(Json j) {
    date = _date(j['date']);
    item = _text(j['item']);
    qty = _int(j['q']);
    reason = _text(j['why']);
    value = _int(j['val']);
    by = _text(j['by']);
  }
}

/// A design typed inside a purchase. It becomes a product when saved.
class NewItem {
  NewItem(this.name, this.category, this.type, this.price);
  final String name;
  final String category;
  final String type;
  final int price;
}

/// One line of a purchase that is not saved yet.
class BuyDraft {
  BuyDraft({
    this.product,
    this.newItem,
    this.variant,
    this.variantName = 'Standard',
    required this.qty,
    required this.unitCost,
    this.code = '',
  });
  final Product? product;
  final NewItem? newItem;
  final int? variant; // null for a new colour or size
  final String variantName;
  int qty;
  int unitCost;
  String code;

  String get name => product?.name ?? newItem?.name ?? '';
  String get category => product?.category ?? newItem?.category ?? 'Other';
  String get title {
    final int? i = variant;
    final String v = i == null ? variantName : product!.variantAt(i).name;
    return v == 'Standard' ? name : '$name ($v)';
  }
}

class Report {
  int orderCount = 0;
  int sales = 0;
  double itemCost = 0;
  int courierPaid = 0;
  int expenses = 0;
  int stockLoss = 0;
  final Map<String, int> bySource = {};
  final Map<Product, int> sold = {};
  double get profit => sales - itemCost - courierPaid - expenses - stockLoss;
}

// ---------- Store ----------

/// The last version of a record that is known to be saved.
class _Saved {
  const _Saved(this.version, this.text);
  final int version;
  final String text;
}

class Store extends ChangeNotifier {
  Store({this.remote, this.files});

  /// Null in the trial version, which saves only on this phone.
  final Remote? remote;
  final AppFiles? files;

  AppUser? user;
  bool started = false;
  bool busy = false;
  bool _pulling = false;

  /// Shown at the top of every page when the phone cannot reach the server.
  String offlineNote = '';

  final Records<Product> products = Records<Product>(
    (a, b) => a.added.compareTo(b.added),
  );
  final Records<Customer> customers = Records<Customer>(
    (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
  );
  final Records<ShopOrder> orders = Records<ShopOrder>(
    (a, b) => b.number.compareTo(a.number),
  );
  final Records<Supplier> suppliers = Records<Supplier>(
    (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
  );
  final Records<Purchase> purchases = Records<Purchase>(
    (a, b) => b.date.compareTo(a.date),
  );
  final Records<Expense> expenses = Records<Expense>(
    (a, b) => b.date.compareTo(a.date),
  );
  final Records<StockChange> stockChanges = Records<StockChange>(
    (a, b) => b.date.compareTo(a.date),
  );
  List<ItemCategory> categories = List<ItemCategory>.of(startCategories);
  int nextOrder = 101;

  final Map<String, _Saved> _saved = {};
  String _cursor = '';
  Map<Customer, List<ShopOrder>>? _byCustomer;

  bool get isTrial => remote == null;
  bool get isOwner => user?.isOwner ?? false;
  String get userName => user?.name ?? '';

  @override
  void notifyListeners() {
    _byCustomer = null;
    super.notifyListeners();
  }

  Product _product(String id) =>
      products.findOr(id, () => Product(id: id, loaded: false));
  Customer _customer(String id) =>
      customers.findOr(id, () => Customer(id: id, loaded: false));
  Supplier _supplier(String id) =>
      suppliers.findOr(id, () => Supplier(id: id, loaded: false));

  // --- Records to and from saved data ---

  Map<String, String> _encode() {
    final Map<String, Json> m = {
      'counter/order': {'n': nextOrder},
      for (final Customer c in customers) 'customer/${c.id}': c.toJson(),
      for (final ShopOrder o in orders) 'order/${o.id}': o.toJson(),
      for (final Product p in products)
        if (!p.isCombo)
          'stock/${p.id}': {
            'q': [for (final Variant v in p.variants) v.stock],
          },
    };
    if (isOwner) {
      m['shop/main'] = {
        'cats': [
          for (final ItemCategory c in categories) [c.name, c.prefix],
        ],
      };
      for (final Product p in products) {
        m['product/${p.id}'] = p.toJson();
        if (!p.isCombo) m['cost/${p.id}'] = {'c': p.cost ?? 0.0};
        if (p.photo.isNotEmpty || _saved.containsKey('photo/${p.id}')) {
          m['photo/${p.id}'] = {'b': p.photo};
        }
      }
      for (final ShopOrder o in orders) {
        m['ordercost/${o.id}'] = o.costJson();
      }
      for (final Supplier s in suppliers) {
        m['supplier/${s.id}'] = s.toJson();
      }
      for (final Purchase p in purchases) {
        m['purchase/${p.id}'] = p.toJson();
      }
      for (final Expense e in expenses) {
        m['expense/${e.id}'] = e.toJson();
      }
      for (final StockChange c in stockChanges) {
        m['fix/${c.id}'] = c.toJson();
      }
    }
    return m.map((k, v) => MapEntry<String, String>(k, jsonEncode(v)));
  }

  void _loadRecord(String key, Json j) {
    final int cut = key.indexOf('/');
    final String id = key.substring(cut + 1);
    switch (key.substring(0, cut)) {
      case 'counter':
        nextOrder = _int(j['n']);
      case 'shop':
        categories = _list(j['cats']).map((dynamic x) {
          final List<dynamic> c = _list(x);
          return ItemCategory(_text(c[0]), _text(c[1]));
        }).toList();
      case 'product':
        _product(id)
          ..load(j, _product)
          ..loaded = true;
        products.refresh();
      case 'stock':
        final List<dynamic> q = _list(j['q']);
        for (int i = 0; i < q.length; i++) {
          _product(id).variantAt(i).stock = _int(q[i]);
        }
      case 'cost':
        _product(id).cost = (j['c'] as num?)?.toDouble() ?? 0;
      case 'photo':
        _product(id).photo = _text(j['b']);
      case 'customer':
        _customer(id)
          ..load(j)
          ..loaded = true;
        customers.refresh();
      case 'order':
        _order(id)
          ..load(j, _product, _customer)
          ..loaded = true;
        orders.refresh();
      case 'ordercost':
        _order(id).loadCosts(j);
      case 'supplier':
        _supplier(id)
          ..load(j)
          ..loaded = true;
        suppliers.refresh();
      case 'purchase':
        purchases.findOr(
            id,
            () => Purchase(Supplier(loaded: false), id: id, loaded: false),
          )
          ..load(j, _product, _supplier)
          ..loaded = true;
        purchases.refresh();
      case 'expense':
        expenses.findOr(id, () => Expense(id: id, loaded: false))
          ..load(j)
          ..loaded = true;
        expenses.refresh();
      case 'fix':
        stockChanges.findOr(id, () => StockChange(id: id, loaded: false))
          ..load(j)
          ..loaded = true;
        stockChanges.refresh();
    }
  }

  ShopOrder _order(String id) => orders.findOr(
    id,
    () => ShopOrder(int.parse(id), Customer(loaded: false), loaded: false),
  );

  void _forgetRecord(String key) {
    final int cut = key.indexOf('/');
    final String id = key.substring(cut + 1);
    switch (key.substring(0, cut)) {
      case 'counter':
        nextOrder = 101;
      case 'shop':
        categories = List<ItemCategory>.of(startCategories);
      case 'product':
        products.remove(id);
      case 'photo':
        products.find(id)?.photo = '';
      case 'customer':
        customers.remove(id);
      case 'order':
        orders.remove(id);
      case 'supplier':
        suppliers.remove(id);
      case 'purchase':
        purchases.remove(id);
      case 'expense':
        expenses.remove(id);
      case 'fix':
        stockChanges.remove(id);
    }
  }

  Map<String, String> _changes() {
    final Map<String, String> now = _encode();
    now.removeWhere((k, text) => _saved[k]?.text == text);
    return now;
  }

  void _rollback() {
    final List<String> keys = _changes().keys.toList()..sort();
    for (final String k in keys) {
      final _Saved? s = _saved[k];
      if (s == null) {
        _forgetRecord(k);
      } else {
        _loadRecord(k, jsonDecode(s.text) as Json);
      }
    }
  }

  /// Every change in the app goes through here. [action] changes the records
  /// and returns a problem to show, or ''. The change is kept only if the
  /// server saved all of it. [action] may run again when another phone saved
  /// first, so it must look at the current records each time.
  Future<String> commit(String Function() action) async {
    if (busy) return 'Still saving. Please wait a moment.';
    busy = true;
    notifyListeners();
    try {
      for (int attempt = 0; attempt < 4; attempt++) {
        final String problem = action();
        if (problem.isNotEmpty) {
          _rollback();
          return problem;
        }
        final Map<String, String> changes = _changes();
        if (changes.isEmpty) return '';
        final Remote? r = remote;
        if (r != null) {
          try {
            await r.save([
              for (final MapEntry<String, String> e in changes.entries)
                {
                  'kind': e.key.substring(0, e.key.indexOf('/')),
                  'id': e.key.substring(e.key.indexOf('/') + 1),
                  'version': _saved[e.key]?.version ?? 0,
                  'data': jsonDecode(e.value),
                },
            ]);
            offlineNote = '';
          } on SaveConflict {
            _rollback();
            await _pull();
            continue;
          }
        }
        changes.forEach((k, text) {
          _saved[k] = _Saved((_saved[k]?.version ?? 0) + 1, text);
        });
        await _writeFiles(changes.keys);
        return '';
      }
      return 'Another phone is saving at the same time. Please try again.';
    } on RemoteProblem catch (e) {
      _rollback();
      if (e.signedOut) user = null;
      return e.message;
    } catch (_) {
      _rollback();
      rethrow;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> _pull() async {
    final Remote? r = remote;
    if (r == null) return;
    _apply(await r.fetch(_cursor));
    await _writeFiles(_lastApplied);
  }

  List<String> _lastApplied = const [];

  void _apply(List<RemoteRecord> rows) {
    final List<RemoteRecord> fresh = rows
        .where((r) => r.version > (_saved[r.key]?.version ?? 0))
        .toList()
      // Orders before their costs, products before their stock.
      ..sort((a, b) => a.key.compareTo(b.key));
    for (final RemoteRecord r in fresh) {
      _loadRecord(r.key, r.data);
    }
    final Map<String, String> now = _encode();
    for (final RemoteRecord r in fresh) {
      _saved[r.key] = _Saved(r.version, now[r.key] ?? jsonEncode(r.data));
    }
    for (final RemoteRecord r in rows) {
      if (r.updatedAt.compareTo(_cursor) > 0) _cursor = r.updatedAt;
    }
    _lastApplied = [for (final RemoteRecord r in fresh) r.key];
  }

  /// Gets changes made on the other phones.
  Future<void> sync() async {
    final Remote? r = remote;
    if (r == null || user == null || busy || _pulling) return;
    _pulling = true;
    try {
      final List<RemoteRecord> rows = await r.fetch(_cursor);
      if (busy) return; // a save started; the next sync gets these again
      _apply(rows);
      offlineNote = '';
      if (_lastApplied.isNotEmpty) await _writeFiles(_lastApplied);
      notifyListeners();
      // A helper's phone does not know costs, so an owner's phone adds them.
      if (isOwner && orders.any((o) => !o.isCustom && o.needsCosts)) {
        await commit(() {
          for (final ShopOrder o in orders) {
            if (!o.isCustom && o.needsCosts) o.fillCosts();
          }
          return '';
        });
      }
    } on RemoteProblem catch (e) {
      if (e.signedOut) {
        user = null;
      } else {
        offlineNote = e.message;
      }
      notifyListeners();
    } finally {
      _pulling = false;
    }
  }

  // --- Starting, signing in and files ---

  Future<void> start() async {
    final Remote? r = remote;
    if (r == null) {
      user = const AppUser('Owner', 'owner');
      if (!await _readFiles()) {
        loadSample();
        _accept();
        await _writeFiles(_saved.keys);
      }
      user = null;
    } else {
      final Json? s = await files?.read('session');
      if (s != null) {
        user = AppUser(_text(s['name']), _text(s['role']));
        r.restore(_text(s['refresh']));
        r.onNewSession = _writeSession;
        await _readFiles();
      }
    }
    started = true;
    notifyListeners();
    await sync();
  }

  void _accept() {
    _changes().forEach((k, text) {
      _saved[k] = _Saved((_saved[k]?.version ?? 0) + 1, text);
    });
  }

  /// Returns a problem to show, or ''.
  Future<String> signIn(String email, String password) async {
    final Remote r = remote!;
    try {
      final AppUser found = await r.signIn(email, password);
      _clear();
      user = found;
      r.onNewSession = _writeSession;
      await _writeSession(r.refreshToken);
      _apply(await r.fetch(''));
      await _writeFiles(_lastApplied);
      notifyListeners();
      return '';
    } on RemoteProblem catch (e) {
      user = null;
      notifyListeners();
      return e.message;
    }
  }

  Future<void> _writeSession(String refresh) async {
    final AppUser? u = user;
    if (u == null) return;
    await files?.write('session', {
      'name': u.name,
      'role': u.role,
      'refresh': refresh,
    });
  }

  Future<void> signOut() async {
    user = null;
    if (!isTrial) {
      _clear();
      remote!.forget();
      await files?.deleteAll();
    }
    notifyListeners();
  }

  void useTrialRole(String role) {
    user = AppUser(role == 'owner' ? 'Owner' : 'Helper', role);
    notifyListeners();
  }

  void _clear() {
    for (final Records<Entity> t in <Records<Entity>>[
      products,
      customers,
      orders,
      suppliers,
      purchases,
      expenses,
      stockChanges,
    ]) {
      t.clear();
    }
    categories = List<ItemCategory>.of(startCategories);
    nextOrder = 101;
    _saved.clear();
    _cursor = '';
  }

  /// Trial version only.
  Future<void> resetSample() async {
    final AppUser? u = user;
    _clear();
    user = const AppUser('Owner', 'owner');
    loadSample();
    _accept();
    user = u;
    await _writeFiles(_saved.keys);
    notifyListeners();
  }

  /// Photos are large, so they are kept in a file of their own.
  Future<void> _writeFiles(Iterable<String> changed) async {
    final AppFiles? f = files;
    if (f == null) return;
    bool isPhoto(String k) => k.startsWith('photo/');
    Json pack(bool photos) => {
      'cursor': _cursor,
      'docs': {
        for (final MapEntry<String, _Saved> e in _saved.entries)
          if (isPhoto(e.key) == photos) e.key: [e.value.version, e.value.text],
      },
    };
    try {
      if (changed.any(isPhoto)) await f.write('photos', pack(true));
      await f.write('shop', pack(false));
    } on Exception catch (e) {
      // The phone is full, for example. The records are still online.
      debugPrint('Could not write the copy on this phone: $e');
    }
  }

  Future<bool> _readFiles() async {
    final Json? shop = await files?.read('shop');
    if (shop == null) return false;
    final Json? photos = await files?.read('photos');
    final Json all = {
      ...shop['docs'] as Json,
      if (photos != null) ...photos['docs'] as Json,
    };
    _cursor = _text(shop['cursor']);
    for (final String k in all.keys.toList()..sort()) {
      final List<dynamic> x = _list(all[k]);
      _loadRecord(k, jsonDecode(_text(x[1])) as Json);
      _saved[k] = _Saved(_int(x[0]), _text(x[1]));
    }
    return true;
  }

  // --- Categories and codes ---

  List<String> get categoryNames => [for (final ItemCategory c in categories) c.name];

  /// The order used wherever items are grouped.
  List<String> get groupOrder => [
    ...categoryNames.where((c) => c != 'Other'),
    setCategory,
    'Other',
  ];

  List<String> get usedCategories =>
      groupOrder.where((c) => products.any((p) => p.category == c)).toList();

  String addCategory(String text) {
    final String name = text.trim();
    if (name.isEmpty) return 'Enter the category name';
    if ([
      ...groupOrder,
      'All',
    ].any((c) => c.toLowerCase() == name.toLowerCase())) {
      return '$name is already there';
    }
    String letters = name.toUpperCase().replaceAll(RegExp('[^A-Z]'), '');
    if (letters.isEmpty) letters = 'C';
    bool taken(String p) => p == 'S' || categories.any((c) => c.prefix == p);
    String prefix = '';
    for (int i = 1; i < letters.length && prefix.isEmpty; i++) {
      final String p = letters[0] + letters[i];
      if (!taken(p)) prefix = p;
    }
    for (int i = 2; prefix.isEmpty; i++) {
      if (!taken('${letters[0]}$i')) prefix = '${letters[0]}$i';
    }
    categories = [...categories]
      ..insert(categories.length - 1, ItemCategory(name, prefix));
    return '';
  }

  String removeCategory(String name) {
    if (products.any((p) => p.category == name)) return '$name has items in it';
    categories = categories.where((c) => c.name != name).toList();
    return '';
  }

  /// The next free code, such as N-04. [extra] is for new items in the same
  /// purchase that are not saved yet.
  String newCode(String category, {int extra = 0}) {
    final String prefix = category == setCategory
        ? 'S'
        : categories
              .firstWhere(
                (c) => c.name == category,
                orElse: () => const ItemCategory('Other', 'O'),
              )
              .prefix;
    final RegExp shape = RegExp('^$prefix-(\\d+)\$');
    int highest = 0;
    for (final Product p in products) {
      final String? n = shape.firstMatch(p.code.toUpperCase())?.group(1);
      if (n != null) highest = max(highest, int.parse(n));
    }
    return '$prefix-${(highest + 1 + extra).toString().padLeft(2, '0')}';
  }

  // --- Products and stock ---

  /// Adds a product, or changes [old]. Stock is set only on a new product.
  String saveProduct({
    Product? old,
    required String name,
    String code = '',
    required String category,
    required String type,
    required int price,
    int cost = 0,
    int lowLimit = 2,
    String purchaseCode = '',
    String? photo,
    List<Variant> variants = const [],
    List<ComboPart> parts = const [],
  }) {
    if (name.trim().isEmpty || price == 0) return 'Add a name and selling price';
    final String wanted = code.trim();
    if (wanted.isNotEmpty &&
        products.any(
          (p) => p != old && p.code.toLowerCase() == wanted.toLowerCase(),
        )) {
      return 'Code $wanted is already used by another item';
    }
    final Product p =
        old ??
        Product(
          cost: parts.isEmpty ? cost.toDouble() : null,
          variants: [for (final Variant v in variants) Variant(v.name, v.stock)],
          parts: List<ComboPart>.of(parts),
        );
    if (wanted.isNotEmpty) {
      p.code = wanted;
    } else if (old == null) {
      p.code = newCode(category);
    }
    p
      ..name = name.trim()
      ..category = category
      ..type = type
      ..price = price
      ..lowLimit = lowLimit
      ..addPurchaseCode(purchaseCode.trim());
    if (photo != null) p.photo = photo;
    products.add(p);
    return '';
  }

  /// Pieces needed for these lines. Combos are opened into their pieces.
  Map<(Product, int), int> _pieces(Product p, int? v, int qty) {
    if (!p.isCombo) return {(p, v ?? 0): qty};
    final Map<(Product, int), int> m = {};
    for (final ComboPart part in p.parts) {
      final (Product, int) k = (part.product, part.index);
      m[k] = (m[k] ?? 0) + part.qty * qty;
    }
    return m;
  }

  /// Empty text means there is enough stock.
  String stockProblem(List<OrderLine> lines) {
    final Map<(Product, int), int> need = {};
    for (final OrderLine l in lines) {
      _pieces(l.product, l.variant, l.qty).forEach((k, q) {
        need[k] = (need[k] ?? 0) + q;
      });
    }
    for (final MapEntry<(Product, int), int> e in need.entries) {
      final (Product p, int i) = e.key;
      final Variant v = p.variantAt(i);
      if (v.stock < e.value) {
        return 'Not enough stock: ${p.name} (${v.name}) has ${v.stock}, '
            'order needs ${e.value}';
      }
    }
    return '';
  }

  void _move(Product p, int? v, int qty) {
    _pieces(p, v, qty).forEach((k, q) => k.$1.variantAt(k.$2).stock += q);
  }

  String correctStock(Product p, int index, int count, String reason) {
    final Variant v = p.variantAt(index);
    final int change = count - v.stock;
    if (change == 0) return '';
    v.stock = count;
    final bool isLoss = change < 0 && reason != 'Count mistake';
    stockChanges.add(
      StockChange(
        item: '${p.name} (${v.name})',
        qty: change,
        reason: reason,
        value: isLoss ? ((p.cost ?? 0) * -change).round() : 0,
        by: userName,
      ),
    );
    return '';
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
    customers.add(customer);
    final ShopOrder o = ShopOrder(nextOrder++, customer)
      ..date = date ?? DateTime.now()
      ..source = source
      ..by = userName
      ..status = source == 'Home' && !isCustom ? 'Delivered' : 'New'
      ..discount = discount
      ..shipCharged = shipCharged
      ..isCustom = isCustom
      ..customNote = customNote
      ..customPrice = customPrice
      ..dueDate = dueDate;
    for (final OrderLine l in lines) {
      o.lines.add(l.copy());
      _move(l.product, l.variant, -l.qty);
    }
    o.fillCosts();
    if (paidNow > 0) {
      o.payments.add(Payment(o.date, payMethod, paidNow, userName));
    }
    orders.add(o);
    return '';
  }

  String addPayment(ShopOrder o, String method, int amount) {
    final int limit = o.due.abs();
    if (amount < 1 || amount > limit) {
      return 'Enter an amount up to ${rupees(limit)}';
    }
    o.payments.add(
      Payment(DateTime.now(), method, o.due < 0 ? -amount : amount, userName),
    );
    return '';
  }

  /// [from] stops a second phone from moving the same order twice.
  String setStatus(ShopOrder o, String from, String to) {
    if (o.status != from) return 'This order is already ${o.status}';
    o.status = to;
    return '';
  }

  String cancelOrder(ShopOrder o) {
    if (!o.isOpen) return 'This order is already ${o.status}';
    for (final OrderLine l in o.lines) {
      _move(l.product, l.variant, l.kept);
    }
    o.status = 'Cancelled';
    return '';
  }

  /// Takes back [qty] pieces. A replacement makes it an exchange.
  String returnItem(
    ShopOrder o,
    int lineIndex, {
    required int qty,
    required bool resaleable,
    required String reason,
    OrderLine? replacement,
  }) {
    final OrderLine line = o.lines[lineIndex];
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
      o.lines.add(replacement.copy());
      o.fillCosts();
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
    return '';
  }

  // --- Purchases and expenses ---

  /// Adds stock, and creates the new items and new colours in [drafts].
  String addPurchase({
    required String supplierName,
    String supplierPhone = '',
    String bill = '',
    required List<BuyDraft> drafts,
    int transport = 0,
    int paid = 0,
    DateTime? date,
  }) {
    final String name = supplierName.trim();
    if (name.isEmpty) return 'Add the supplier name';
    if (drafts.isEmpty || drafts.any((d) => d.qty < 1)) {
      return 'Add items with a quantity';
    }
    final Supplier supplier = suppliers.firstWhere(
      (s) => s.name.toLowerCase() == name.toLowerCase(),
      orElse: () => Supplier(name: name),
    );
    if (supplierPhone.trim().isNotEmpty) supplier.phone = supplierPhone.trim();
    suppliers.add(supplier);
    final Purchase buy = Purchase(supplier)
      ..date = date ?? DateTime.now()
      ..bill = bill.trim()
      ..transport = transport
      ..paid = paid
      ..by = userName;
    final Map<NewItem, Product> made = {};
    for (final BuyDraft d in drafts) {
      Product? p = d.product;
      final NewItem? n = d.newItem;
      if (p == null && n != null) {
        p = made.putIfAbsent(n, () {
          final Product x = Product(
            name: n.name,
            code: newCode(n.category),
            category: n.category,
            type: n.type,
            price: n.price,
            cost: 0,
          );
          products.add(x);
          return x;
        });
      }
      if (p == null) return 'Choose an item';
      int i = d.variant ?? -1;
      if (i < 0) {
        i = p.variants.indexWhere(
          (v) => v.name.toLowerCase() == d.variantName.toLowerCase(),
        );
        if (i < 0) {
          p.variants.add(Variant(d.variantName));
          i = p.variants.length - 1;
        }
      }
      final String code = d.code.trim();
      p.addPurchaseCode(code);
      buy.lines.add(PurchaseLine(p, i, d.qty, d.unitCost, code));
    }
    if (paid > buy.total) return 'Paid amount is more than the total';
    final int value = buy.itemsTotal;
    final int pieces = buy.lines.fold<int>(0, (s, l) => s + l.qty);
    for (final PurchaseLine l in buy.lines) {
      // Transport is shared by value, or by pieces if every cost is zero.
      final double share = value > 0
          ? transport * l.value / value
          : transport * l.qty / pieces;
      final Product p = l.product;
      final int old = p.stock;
      p.cost = (old * (p.cost ?? 0) + l.value + share) / (old + l.qty);
      p.variantAt(l.variant).stock += l.qty;
    }
    purchases.add(buy);
    return '';
  }

  String paySupplier(Purchase p, int amount) {
    if (amount < 1 || amount > p.due) {
      return 'Enter an amount up to ${rupees(p.due)}';
    }
    p.paid += amount;
    return '';
  }

  String addExpense(String type, int amount, String note) {
    if (amount < 1) return 'Add the amount';
    expenses.add(
      Expense(type: type, amount: amount, note: note.trim(), by: userName),
    );
    return '';
  }

  // --- Lists, search and totals ---

  Map<Customer, List<ShopOrder>> get _orderMap {
    final Map<Customer, List<ShopOrder>>? ready = _byCustomer;
    if (ready != null) return ready;
    final Map<Customer, List<ShopOrder>> m = {};
    for (final ShopOrder o in orders) {
      (m[o.customer] ??= []).add(o);
    }
    return _byCustomer = m;
  }

  List<ShopOrder> ordersOf(Customer c) => _orderMap[c] ?? const [];

  int dueFrom(Customer c) =>
      ordersOf(c).fold<int>(0, (s, o) => s + max(0, o.due));

  int get totalDue => orders.fold<int>(0, (s, o) => s + max(0, o.due));

  List<Product> get lowStock => products.where((p) => p.isLow).toList();

  double get stockValue => products
      .where((p) => !p.isCombo)
      .fold<double>(0, (s, p) => s + (p.cost ?? 0) * p.stock);

  List<(Purchase, PurchaseLine)> historyOf(Product p) => [
    for (final Purchase b in purchases)
      for (final PurchaseLine l in b.lines)
        if (l.product == p) (b, l),
  ];

  /// Finds items by name, category, item code, purchase code or bill number.
  List<Product> search(String text) {
    final String q = text.trim().toLowerCase();
    if (q.isEmpty) return products.toList();
    final Set<Product> onBill = {
      for (final Purchase b in purchases)
        if (b.bill.toLowerCase().contains(q))
          for (final PurchaseLine l in b.lines) l.product,
    };
    return products
        .where(
          (p) =>
              onBill.contains(p) ||
              [
                p.name,
                p.category,
                p.code,
                ...p.purchaseCodes,
              ].any((t) => t.toLowerCase().contains(q)),
        )
        .toList();
  }

  List<Purchase> searchPurchases(String text) {
    final String q = text.trim().toLowerCase();
    return purchases
        .where(
          (b) => [
            b.supplier.name,
            b.bill,
            for (final PurchaseLine l in b.lines) ...[
              l.code,
              l.product.name,
              l.product.code,
            ],
          ].any((t) => t.toLowerCase().contains(q)),
        )
        .toList();
  }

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

  /// Text she can paste into WhatsApp.
  String billText(ShopOrder o) {
    final StringBuffer b = StringBuffer()
      ..writeln(shopName)
      ..writeln('Bill no. ${o.number}, ${dateText(o.date)}')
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

  // --- Sample data for the trial version ---

  void loadSample() {
    final DateTime now = DateTime.now();
    DateTime ago(int days) => now.subtract(Duration(days: days));
    int count = 0;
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
        added: ago(60).add(Duration(minutes: count++)),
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

    final Product jhumka = add(
      'Pearl Jhumka', 'E-01', 'Earrings', 'Imitation', 110, 299, //
      {'Gold': 9, 'Silver': 6},
    );
    final Product hoops = add(
      'Twist Hoops', 'E-02', 'Earrings', 'Anti-tarnish', 134, 399, //
      {'Standard': 2},
    );
    final Product choker = add(
      'Kundan Choker', 'N-01', 'Necklace', 'Imitation', 320, 849, //
      {'Green': 4, 'Maroon': 3},
    );
    final Product chain = add(
      'Layered Chain', 'N-02', 'Necklace', 'Anti-tarnish', 210, 599, //
      {'Standard': 2},
    );
    final Product ring = add(
      'Stone Ring', 'R-01', 'Ring', 'Anti-tarnish', 90, 249, //
      {'Size 6': 3, 'Size 7': 2, 'Size 8': 4},
    );
    final Product bangles = add(
      'Antique Bangles', 'B-01', 'Bangles', 'Imitation', 180, 449, //
      {'2.4': 2, '2.6': 1},
    );
    add(
      'Oxidised Nose Pin', 'NP-01', 'Nose Pin', 'Imitation', 25, 79, //
      {'Standard': 20},
    );
    final Product combo = Product(
      added: ago(59),
      name: 'Festive Set',
      code: 'S-01',
      category: setCategory,
      price: 1049,
      lowLimit: 1,
      parts: [ComboPart(choker, 0, 1), ComboPart(jhumka, 0, 1)],
    );
    products.add(combo);

    addPurchase(
      supplierName: 'Sample Wholesaler',
      supplierPhone: '00000 00003',
      bill: 'SW-1182',
      drafts: [
        BuyDraft(
          product: hoops, variant: 0, qty: 10, unitCost: 130, code: 'TH-44', //
        ),
        BuyDraft(
          product: chain, variant: 0, qty: 6, unitCost: 200, code: 'LC-17', //
        ),
      ],
      transport: 160,
      paid: 2000,
      date: ago(12),
    );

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
      address: 'Sample address, Surat',
    );
    OrderLine line(Product p, [int variant = 0]) => OrderLine(
      product: p,
      variant: p.isCombo ? null : variant,
      qty: 1,
      price: p.price,
    );
    void ship(String tracking) => orders.first
      ..courier = 'Sample Courier'
      ..tracking = tracking
      ..shipPaid = 55;

    addOrder(
      customer: r,
      source: 'Instagram',
      lines: [line(chain)],
      shipCharged: 60,
      paidNow: 659,
      date: ago(6),
    );
    ship('TRACK-001');
    orders.first.status = 'Delivered';
    addOrder(
      customer: a,
      source: 'Instagram',
      lines: [line(hoops), line(ring)],
      shipCharged: 60,
      paidNow: 708,
      date: ago(4),
    );
    ship('TRACK-002');
    orders.first.status = 'Shipped';
    addOrder(
      customer: m,
      source: 'Home',
      lines: [line(bangles), line(hoops)],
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
      dueDate: now.add(const Duration(days: 5)),
      date: ago(2),
    );
    orders.first
      ..status = 'Making'
      ..makingCost = 450;
    addOrder(
      customer: m,
      source: 'WhatsApp',
      lines: [line(ring, 1)],
      shipCharged: 60,
      date: ago(1),
    );
    orders.first.status = 'Packed';
    addOrder(
      customer: a,
      source: 'Instagram',
      lines: [line(combo)],
      shipCharged: 60,
      paidNow: 1109,
    );
    expenses.add(
      Expense(
        date: ago(4),
        type: 'Packaging',
        amount: 350,
        note: 'Boxes and pouches',
        by: 'Owner',
      ),
    );
  }
}
