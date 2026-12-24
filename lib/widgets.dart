// Colours and small building blocks used by every screen.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'data.dart';
import 'sync.dart';

/// The one store the whole app uses.
Store store = Store(
  remote: supabaseUrl.isEmpty || supabaseKey.isEmpty
      ? null
      : Remote(supabaseUrl, supabaseKey),
  files: AppFiles.standard(),
);

const Color plum = Color(0xFF6B2148);
const Color brass = Color(0xFFE9B949);
const Color ink = Color(0xFF2A1420);
const Color dim = Color(0xFF6D5562);
const Color cardColor = Color(0xFFF8F1F5);
const Color lineColor = Color(0xFFE4D3DC);
const Color goodColor = Color(0xFF1B6648);
const Color warnColor = Color(0xFF8A5000);
const Color badColor = Color(0xFFB0261E);

const String titleFont = 'RozhaOne';

ThemeData appTheme() {
  final ColorScheme colors = ColorScheme.fromSeed(seedColor: plum).copyWith(
    primary: plum,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: ink,
    onSurfaceVariant: dim,
    outline: const Color(0xFFBFA6B3),
    outlineVariant: lineColor,
    secondaryContainer: plum,
    onSecondaryContainer: Colors.white,
    error: badColor,
  );
  final RoundedRectangleBorder round = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );
  const Size tall = Size(64, 50);
  const TextStyle strong = TextStyle(
    fontFamily: 'Mukta',
    fontSize: 16,
    fontWeight: FontWeight.w700,
  );
  return ThemeData(
    colorScheme: colors,
    fontFamily: 'Mukta',
    scaffoldBackgroundColor: Colors.white,
    appBarTheme: const AppBarTheme(
      backgroundColor: plum,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: titleFont,
        fontSize: 26,
        color: Colors.white,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFBFA6B3)),
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 4),
      color: cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: tall,
        shape: round,
        textStyle: strong,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: tall,
        shape: round,
        textStyle: strong,
        side: const BorderSide(color: plum, width: 1.5),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: plum,
      checkmarkColor: Colors.white,
      showCheckmark: false,
      side: const BorderSide(color: lineColor, width: 1.5),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: brass,
      foregroundColor: ink,
      extendedTextStyle: strong,
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
    ),
  );
}

Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: (_) => page));

void showNote(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

int numberOf(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;

/// Saves a change. Shows the problem, or [done] when it is saved.
Future<bool> save(
  BuildContext context,
  String Function() action, {
  String done = '',
}) async {
  final String problem = await store.commit(action);
  if (!context.mounted) return problem.isEmpty;
  final String text = problem.isEmpty ? done : problem;
  if (text.isNotEmpty) showNote(context, text);
  return problem.isEmpty;
}

/// Saves a form and closes it. The form stays open if it was not saved.
Future<void> saveAndClose(
  BuildContext context,
  String Function() action, {
  String done = '',
}) async {
  if (await save(context, action, done: done) && context.mounted) {
    Navigator.pop(context);
  }
}

/// Shows that a save is running, or that the phone is offline.
class StatusStrip extends StatelessWidget {
  const StatusStrip({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      if (store.busy) return const LinearProgressIndicator(color: brass);
      if (store.offlineNote.isEmpty) return const SizedBox.shrink();
      return Material(
        color: const Color(0xFFFBEBCB),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Text('${store.offlineNote} Showing saved data.'),
              ),
              TextButton(onPressed: store.sync, child: const Text('Try again')),
            ],
          ),
        ),
      );
    },
  );
}

/// A page that redraws whenever stock, orders or payments change.
class LivePage extends StatelessWidget {
  const LivePage({
    super.key,
    required this.title,
    required this.builder,
    this.action,
    this.top,
  });

  final String title;
  final List<Widget> Function(BuildContext context) builder;
  final Widget? action;

  /// Drawn at full width above the list.
  final Widget Function(BuildContext context)? top;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final Widget? head = top?.call(context);
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        floatingActionButton: action,
        body: Column(
          children: [
            const StatusStrip(),
            Expanded(
              child: RefreshIndicator(
                onRefresh: store.sync,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    ?head,
                    const SizedBox(height: 12),
                    for (final Widget w in builder(context))
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: w,
                      ),
                    const SizedBox(height: 96),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// A form with its save button always in reach at the bottom.
class FormPage extends StatelessWidget {
  const FormPage({
    super.key,
    required this.title,
    required this.children,
    required this.saveLabel,
    required this.onSave,
  });

  final String title;
  final List<Widget> children;
  final String saveLabel;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          12 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) => FilledButton(
            onPressed: store.busy ? null : onSave,
            child: Text(store.busy ? 'Saving' : saveLabel),
          ),
        ),
      ),
    ),
    body: Column(
      children: [
        const StatusStrip(),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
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

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),
    child: Text(
      text,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
    ),
  );
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(color: dim),
    ),
  );
}

class Tag extends StatelessWidget {
  const Tag(this.text, this.color, {super.key});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
    decoration: BoxDecoration(
      border: Border.all(color: color, width: 1.5),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700),
    ),
  );
}

Color statusColor(String s) {
  switch (s) {
    case 'Delivered':
      return goodColor;
    case 'Cancelled':
    case 'Returned':
      return badColor;
    default:
      return ink;
  }
}

Color payColor(ShopOrder o) {
  if (o.due > 0) return warnColor;
  if (o.due < 0) return badColor;
  return goodColor;
}

/// Label on the left, value on the right.
class ValueRow extends StatelessWidget {
  const ValueRow(this.label, this.value, {super.key, this.strong = false});
  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final TextStyle style = TextStyle(
      fontSize: strong ? 18 : 16,
      fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: lineColor)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 3, child: Text(label, style: style)),
          const SizedBox(width: 12),
          Flexible(
            flex: 2,
            child: Text(value, style: style, textAlign: TextAlign.right),
          ),
        ],
      ),
    );
  }
}

class Field extends StatelessWidget {
  const Field(
    this.label,
    this.controller, {
    super.key,
    this.number = false,
    this.money = false,
    this.phone = false,
    this.onChanged,
    this.lines = 1,
  });

  final String label;
  final TextEditingController controller;
  final bool number;
  final bool money;
  final bool phone;
  final ValueChanged<String>? onChanged;
  final int lines;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: TextField(
      controller: controller,
      onChanged: onChanged,
      maxLines: lines,
      keyboardType: number || money
          ? TextInputType.number
          : phone
          ? TextInputType.phone
          : null,
      textCapitalization: TextCapitalization.sentences,
      inputFormatters: number || money
          ? [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(8),
            ]
          : null,
      decoration: InputDecoration(
        labelText: label,
        prefixText: money ? '₹ ' : null,
      ),
    ),
  );
}

class SearchBox extends StatelessWidget {
  const SearchBox(this.controller, this.onChanged, {super.key});
  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TextField(
      controller: controller,
      decoration: const InputDecoration(
        labelText: 'Search name, code or bill no.',
        prefixIcon: Icon(Icons.search),
      ),
      onChanged: (_) => onChanged(),
    ),
  );
}

class Choice extends StatelessWidget {
  const Choice({
    super.key,
    required this.options,
    required this.value,
    required this.onPick,
    this.oneLine = false,
    this.extra,
  });
  final List<String> options;
  final String value;
  final ValueChanged<String> onPick;
  final bool oneLine;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final List<Widget> chips = [
      for (final String o in options)
        ChoiceChip(
          label: Text(
            o,
            style: TextStyle(
              fontSize: 15,
              color: o == value ? Colors.white : ink,
            ),
          ),
          selected: o == value,
          onSelected: (_) => onPick(o),
        ),
      ?extra,
    ];
    return oneLine
        ? SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(spacing: 8, children: chips),
          )
        : Wrap(spacing: 8, children: chips);
  }
}

/// Category chips with a way to add one more.
class CategoryChoice extends StatelessWidget {
  const CategoryChoice({super.key, required this.value, required this.onPick});
  final String value;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => Choice(
      options: store.categoryNames,
      value: value,
      onPick: onPick,
      extra: ActionChip(
        label: const Text('+ New category'),
        onPressed: () async {
          final String? name = await newCategory(context);
          if (name != null) onPick(name);
        },
      ),
    ),
  );
}

/// Returns the name of the category that was added.
Future<String?> newCategory(BuildContext context) async {
  final String? name = await askText(context, 'New category', 'Category name');
  if (name == null || !context.mounted) return null;
  final bool ok = await save(
    context,
    () => store.addCategory(name),
    done: 'Category added',
  );
  return ok ? name.trim() : null;
}

class QtyStepper extends StatelessWidget {
  const QtyStepper({super.key, required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        tooltip: 'Less',
        onPressed: () => onChanged(value - 1),
        icon: const Icon(Icons.remove_circle_outline, size: 30),
      ),
      Text(
        '$value',
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      IconButton(
        tooltip: 'More',
        onPressed: () => onChanged(value + 1),
        icon: const Icon(Icons.add_circle_outline, size: 30),
      ),
    ],
  );
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String text,
  String yes,
) async {
  final bool? ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(text),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Go back'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return ok ?? false;
}

Future<String?> askText(BuildContext context, String title, String label) {
  final TextEditingController text = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      scrollable: true,
      content: Field(label, text),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Go back'),
        ),
        FilledButton(
          onPressed: () {
            if (text.text.trim().isNotEmpty) {
              Navigator.pop(context, text.text.trim());
            }
          },
          child: const Text('Add'),
        ),
      ],
    ),
  );
}

/// Asks for a number and, if [options] is given, one choice.
Future<(int, String)?> askNumber(
  BuildContext context,
  String title,
  String label,
  int suggested, {
  List<String> options = const [],
  bool money = true,
}) {
  final TextEditingController amount = TextEditingController(
    text: '$suggested',
  );
  String option = options.isEmpty ? '' : options.first;
  return showDialog<(int, String)>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: Text(title),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Field(label, amount, money: money, number: !money),
            if (options.isNotEmpty)
              Choice(
                options: options,
                value: option,
                onPick: (m) => setLocal(() => option = m),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Go back'),
          ),
          FilledButton(
            onPressed: () {
              if (amount.text.trim().isNotEmpty) {
                Navigator.pop(context, (numberOf(amount), option));
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

const Set<String> _drawn = {
  'earrings', 'necklace', 'ring', 'bangles', 'bracelet', 'mangalsutra', //
  'maang_tikka', 'nose_pin', 'anklet', 'pendant', 'chain', 'set',
};

/// The product photo, or a drawing of its category.
class Picture extends StatelessWidget {
  const Picture({super.key, required this.category, this.product, this.size = 52});
  Picture.of(Product this.product, {super.key, this.size = 52})
    : category = product.category;

  final String category;
  final Product? product;
  final double size;

  @override
  Widget build(BuildContext context) {
    final Uint8List? photo = product?.photoBytes;
    final String file = category.toLowerCase().replaceAll(' ', '_');
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.23),
      child: Container(
        width: size,
        height: size,
        color: plum,
        child: photo != null
            ? Image.memory(photo, fit: BoxFit.cover, gaplessPlayback: true)
            : Padding(
                padding: EdgeInsets.all(size * 0.13),
                child: Image.asset(
                  'assets/cat/${_drawn.contains(file) ? file : 'other'}.png',
                ),
              ),
      ),
    );
  }
}

/// A picture, two or three lines of text and something on the right.
class PictureCard extends StatelessWidget {
  const PictureCard({
    super.key,
    this.picture,
    required this.title,
    this.lines = const [],
    this.trailing,
    this.below,
    this.onTap,
  });
  final Widget? picture;
  final String title;
  final List<String> lines;
  final Widget? trailing;
  final Widget? below;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget? pic = picture;
    final Widget? extra = below;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (pic != null) ...[pic, const SizedBox(width: 12)],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                        for (final String l in lines.where((l) => l.isNotEmpty))
                          Text(
                            l,
                            style: const TextStyle(color: dim, height: 1.3),
                          ),
                      ],
                    ),
                  ),
                  if (trailing != null) ...[const SizedBox(width: 8), trailing!],
                ],
              ),
              if (extra != null) ...[const SizedBox(height: 6), extra],
            ],
          ),
        ),
      ),
    );
  }
}

/// Items under their category names.
List<Widget> grouped<T>(
  Iterable<T> items,
  String Function(T item) category,
  Widget Function(T item) draw,
) {
  final List<Widget> out = [];
  for (final String c in store.groupOrder) {
    final List<T> here = items.where((i) => category(i) == c).toList();
    if (here.isEmpty) continue;
    out
      ..add(Heading('$c (${here.length})'))
      ..addAll(here.map(draw));
  }
  return out;
}

class PhotoButton extends StatelessWidget {
  const PhotoButton({
    super.key,
    required this.category,
    required this.photo,
    required this.onPhoto,
  });
  final String category;
  final String photo;
  final ValueChanged<String> onPhoto;

  Future<void> _take(BuildContext context, ImageSource from) async {
    try {
      final XFile? f = await ImagePicker().pickImage(
        source: from,
        maxWidth: 480,
        maxHeight: 480,
        imageQuality: 70,
      );
      if (f != null) onPhoto(base64Encode(await f.readAsBytes()));
    } on Exception {
      if (context.mounted) showNote(context, 'That photo could not be opened.');
    }
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Picture.of(Product(category: category)..photo = photo, size: 84),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextButton.icon(
              onPressed: () => _take(context, ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Take photo'),
            ),
            TextButton.icon(
              onPressed: () => _take(context, ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Choose from gallery'),
            ),
          ],
        ),
      ),
    ],
  );
}
