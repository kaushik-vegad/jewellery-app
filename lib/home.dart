import 'package:flutter/material.dart';

import 'data.dart';
import 'more.dart';
import 'orders.dart';
import 'stock.dart';
import 'widgets.dart';

class HomeTab extends StatelessWidget {
  const HomeTab({super.key});

  @override
  Widget build(BuildContext context) => LivePage(
    title: shopName,
    action: const NewOrderButton(heroTag: 'home'),
    builder: (context) {
      final DateTime now = DateTime.now();
      final Report today = store.report(now, now);
      final List<ShopOrder> toDo = store.orders
          .where((o) => o.isOpen && o.status != 'Shipped')
          .toList();
      final List<Product> low = store.lowStock;
      return [
        if (store.isOwner)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  ValueRow(
                    "Today's sales",
                    rupees(today.sales),
                    strong: true,
                  ),
                  ValueRow('Orders today', '${today.orderCount}'),
                ],
              ),
            ),
          ),
        Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            title: const Text('Money due from customers'),
            trailing: Text(
              rupees(store.totalDue),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            onTap: () => openPage<void>(context, const MoneyDuePage()),
          ),
        ),
        Heading('Orders to prepare (${toDo.length})'),
        if (toDo.isEmpty)
          const EmptyNote('Nothing waiting. All orders are sent.'),
        for (final ShopOrder o in toDo) OrderCard(o),
        Heading('Low stock (${low.length})'),
        if (low.isEmpty) const EmptyNote('No item is running low.'),
        for (final Product p in low) ProductCard(p),
      ];
    },
  );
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
