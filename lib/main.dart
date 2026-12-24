import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data.dart';
import 'home.dart';
import 'more.dart';
import 'orders.dart';
import 'stock.dart';
import 'widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const JewelleryApp());
  unawaited(store.start());
}

class JewelleryApp extends StatelessWidget {
  const JewelleryApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: shopName,
    debugShowCheckedModeBanner: false,
    theme: appTheme(),
    home: const Gate(),
  );
}

/// Shows the loading, sign-in or main screen.
class Gate extends StatefulWidget {
  const Gate({super.key});

  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  bool _wasIn = false;

  @override
  void initState() {
    super.initState();
    store.addListener(_check);
  }

  @override
  void dispose() {
    store.removeListener(_check);
    super.dispose();
  }

  /// After signing out, pages opened on top must close too.
  void _check() {
    final bool isIn = store.user != null;
    if (_wasIn && !isIn && mounted) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
    _wasIn = isIn;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      if (!store.started) {
        return const Scaffold(
          backgroundColor: plum,
          body: Center(child: CircularProgressIndicator(color: brass)),
        );
      }
      if (store.user != null) return const Shell();
      return store.isTrial ? const ChooseUser() : const SignIn();
    },
  );
}

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        Container(
          width: double.infinity,
          color: plum,
          padding: const EdgeInsets.fromLTRB(24, 72, 24, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                spacing: 14,
                children: [
                  for (final String c in ['earrings', 'necklace', 'bangles'])
                    Image.asset('assets/cat/$c.png', width: 54, height: 54),
                ],
              ),
              const SizedBox(height: 18),
              const Text(
                shopName,
                style: TextStyle(
                  fontFamily: titleFont,
                  fontSize: 38,
                  height: 1.1,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Trial version: no online database yet.
class ChooseUser extends StatelessWidget {
  const ChooseUser({super.key});

  @override
  Widget build(BuildContext context) => WelcomePage(
    children: [
      const Text(
        'Trial version with sample data. It saves only on this phone, so keep '
        'using your notebook for real orders.',
        style: TextStyle(fontSize: 16),
      ),
      const SizedBox(height: 20),
      FilledButton(
        onPressed: () => store.useTrialRole('owner'),
        child: const Text('Open as owner'),
      ),
      const SizedBox(height: 10),
      OutlinedButton(
        onPressed: () => store.useTrialRole('helper'),
        child: const Text('Open as helper'),
      ),
      const SizedBox(height: 16),
      const Text(
        'A helper cannot see cost, profit, purchases, expenses or reports.',
        style: TextStyle(color: dim),
      ),
    ],
  );
}

class SignIn extends StatefulWidget {
  const SignIn({super.key});

  @override
  State<SignIn> createState() => _SignInState();
}

class _SignInState extends State<SignIn> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _hide = true;
  bool _wait = false;

  Future<void> _go() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      showNote(context, 'Enter your email and password');
      return;
    }
    setState(() => _wait = true);
    final String problem = await store.signIn(_email.text, _password.text);
    if (!mounted) return;
    setState(() => _wait = false);
    if (problem.isNotEmpty) showNote(context, problem);
  }

  @override
  Widget build(BuildContext context) => WelcomePage(
    children: [
      TextField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        autocorrect: false,
        decoration: const InputDecoration(labelText: 'Email'),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _password,
        obscureText: _hide,
        autofillHints: const [AutofillHints.password],
        onSubmitted: (_) => _go(),
        decoration: InputDecoration(
          labelText: 'Password',
          suffixIcon: IconButton(
            tooltip: _hide ? 'Show password' : 'Hide password',
            onPressed: () => setState(() => _hide = !_hide),
            icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
          ),
        ),
      ),
      const SizedBox(height: 18),
      FilledButton(
        onPressed: _wait ? null : _go,
        child: Text(_wait ? 'Signing in' : 'Sign in'),
      ),
    ],
  );
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int _tab = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    if (store.isTrial) return;
    _timer = Timer.periodic(const Duration(seconds: 45), (_) => store.sync());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      store.sync();
      _startTimer();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _tab,
      children: [
        HomeTab(onTab: (i) => setState(() => _tab = i)),
        const OrdersTab(),
        const StockTab(),
        const CustomersTab(),
        const MoreTab(),
      ],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (i) => setState(() => _tab = i),
      destinations: [
        for (final (IconData icon, String label) in const [
          (Icons.home_outlined, 'Home'),
          (Icons.receipt_long_outlined, 'Orders'),
          (Icons.inventory_2_outlined, 'Stock'),
          (Icons.people_outline, 'Customers'),
          (Icons.menu, 'More'),
        ])
          NavigationDestination(
            icon: Icon(icon),
            selectedIcon: Icon(icon, color: Colors.white),
            label: label,
          ),
      ],
    ),
  );
}
