import 'dart:math';

import 'package:flutter/material.dart';

import 'data.dart';
import 'more.dart';
import 'orders.dart';
import 'stock.dart';
import 'widgets.dart';

class HomeTab extends StatelessWidget {
  const HomeTab({super.key, required this.onTab});
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context) => LivePage(
    title: shopName,
    action: const NewOrderButton(heroTag: 'home'),
    top: (context) =>
        store.isOwner ? const SalesHero() : const SizedBox.shrink(),
    builder: (context) {
      final List<ShopOrder> toDo = store.orders
          .where((o) => o.isOpen && o.status != 'Shipped')
          .toList();
      final List<Product> low = store.lowStock;
      Widget quick(String text, Widget page) => FilledButton.tonal(
        style: FilledButton.styleFrom(
          backgroundColor: cardColor,
          foregroundColor: plum,
        ),
        onPressed: () => openPage<void>(context, page),
        child: Text(text),
      );
      return [
        Row(
          spacing: 8,
          children: [
            _Count('${toDo.length}', 'to prepare', ink, () => onTab(1)),
            _Count(
              rupees(store.totalDue),
              'money due',
              warnColor,
              () => openPage<void>(context, const MoneyDuePage()),
            ),
            _Count('${low.length}', 'low stock', badColor, () => onTab(2)),
          ],
        ),
        if (store.isOwner) ...[
          const SizedBox(height: 8),
          Row(
            spacing: 8,
            children: [
              Expanded(child: quick('Add purchase', const NewPurchasePage())),
              Expanded(child: quick('Add product', const ProductFormPage())),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            spacing: 8,
            children: [
              Expanded(child: quick('Add expense', const NewExpensePage())),
              Expanded(child: quick('See reports', const ReportsPage())),
            ],
          ),
        ],
        const Heading('Orders to prepare'),
        if (toDo.isEmpty)
          const EmptyNote('Nothing waiting. All orders are sent.'),
        for (final ShopOrder o in toDo) OrderCard(o),
        const Heading('Low stock'),
        if (low.isEmpty) const EmptyNote('No item is running low.'),
        for (final Product p in low) ProductCard(p),
      ];
    },
  );
}

class _Count extends StatelessWidget {
  const _Count(this.value, this.label, this.color, this.onTap);
  final String value;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                    color: color,
                  ),
                ),
              ),
              Text(label),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Today's sales and the last 7 days on the plum background.
class SalesHero extends StatelessWidget {
  const SalesHero({super.key});

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: store, builder: (_, _) => _draw());

  Widget _draw() {
    final DateTime now = DateTime.now();
    final Report today = store.report(now, now);
    final List<(String, int)> week = [
      for (int i = 6; i >= 0; i--)
        () {
          final DateTime d = DateTime(now.year, now.month, now.day - i);
          return (weekdays[d.weekday - 1], store.report(d, d).sales);
        }(),
    ];
    final int most = week.fold<int>(1, (m, d) => max(m, d.$2));
    final int sum = week.fold<int>(0, (s, d) => s + d.$2);
    return Container(
      color: plum,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Today's sales"),
            Text(
              rupees(today.sales),
              style: const TextStyle(
                fontFamily: titleFont,
                fontSize: 46,
                height: 1.15,
              ),
            ),
            Text(
              'Orders today: ${today.orderCount}. Last 7 days: ${rupees(sum)}',
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 8,
              children: [
                for (int i = 0; i < week.length; i++)
                  Expanded(
                    child: Column(
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            week[i].$2 == 0 ? '' : rupees(week[i].$2),
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        Container(
                          height: 3 + 62 * max(0, week[i].$2) / most,
                          decoration: BoxDecoration(
                            color: i == 6 ? brass : const Color(0x55FFFFFF),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ),
                        Text(week[i].$1, style: const TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class MoneyDuePage extends StatelessWidget {
  const MoneyDuePage({super.key});

  @override
  Widget build(BuildContext context) => LivePage(
    title: 'Money due',
    builder: (context) {
      final List<Customer> owing =
          store.customers.where((c) => store.dueFrom(c) > 0).toList()
            ..sort((a, b) => store.dueFrom(b).compareTo(store.dueFrom(a)));
      return [
        ValueRow('Total', rupees(store.totalDue), strong: true),
        if (owing.isEmpty) const EmptyNote('Everyone has paid.'),
        for (final Customer c in owing) CustomerCard(c),
      ];
    },
  );
}
