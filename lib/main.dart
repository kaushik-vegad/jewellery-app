import 'package:flutter/material.dart';

import 'data.dart';
import 'home.dart';
import 'more.dart';
import 'orders.dart';
import 'stock.dart';
import 'widgets.dart';

void main() => runApp(const JewelleryApp());

class JewelleryApp extends StatelessWidget {
  const JewelleryApp({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.fromSeed(
      seedColor: const Color(0xFF6B2148),
    );
    return MaterialApp(
      title: shopName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: colors,
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          margin: const EdgeInsets.symmetric(vertical: 5),
          color: colors.surfaceContainerLow,
        ),
      ),
      home: ListenableBuilder(
        listenable: store,
        builder: (context, _) =>
            store.user == null ? const ChooseUser() : const Shell(),
      ),
    );
  }
}

/// Stands in for the real login, which comes with the online database.
class ChooseUser extends StatelessWidget {
  const ChooseUser({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                shopName,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Trial version with sample data. Anything you add is cleared '
                'when the app closes, so keep using your notebook for real '
                'orders.',
              ),
              const SizedBox(height: 24),
              for (final AppUser u in trialUsers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: FilledButton.tonal(
                    onPressed: () => store.setUser(u),
                    child: Text('Open as ${u.name}'),
                  ),
                ),
              const Text(
                'Helper cannot see cost, profit, purchases or reports.',
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _tab,
      children: const [
        HomeTab(),
        OrdersTab(),
        StockTab(),
        CustomersTab(),
        MoreTab(),
      ],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (i) => setState(() => _tab = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
        NavigationDestination(
          icon: Icon(Icons.receipt_long_outlined),
          label: 'Orders',
        ),
        NavigationDestination(
          icon: Icon(Icons.inventory_2_outlined),
          label: 'Stock',
        ),
        NavigationDestination(
          icon: Icon(Icons.people_outline),
          label: 'Customers',
        ),
        NavigationDestination(icon: Icon(Icons.menu), label: 'More'),
      ],
    ),
  );
}
