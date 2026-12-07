import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/ledger.dart';
import 'ui/accounts.dart';
import 'ui/entry.dart';
import 'ui/kit.dart';
import 'ui/nav.dart';
import 'ui/reminders.dart';
import 'ui/reports.dart';
import 'ui/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Ledger.I.load();
  runApp(const LedgerApp());
}

class LedgerApp extends StatelessWidget {
  const LedgerApp({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Ledger.I,
      builder: (context, _) {
        final m = Ledger.I.themeMode;
        return MaterialApp(
          title: 'دفتر الحسابات الذكي',
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: buildTheme(false),
          darkTheme: buildTheme(true),
          themeMode: m == 1 ? ThemeMode.light : (m == 2 ? ThemeMode.dark : ThemeMode.system),
          builder: (context, child) {
            // a wide screen keeps a phone's comfortable width in the middle
            final mq = MediaQuery.of(context);
            const maxW = 720.0;
            if (child == null || mq.size.width <= maxW) return child ?? const SizedBox.shrink();
            return ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: Center(
                child: SizedBox(
                  width: maxW,
                  child: MediaQuery(data: mq.copyWith(size: Size(maxW, mq.size.height)), child: ClipRect(child: child)),
                ),
              ),
            );
          },
          home: const RootNav(),
        );
      },
    );
  }
}

class RootNav extends StatefulWidget {
  const RootNav({super.key});
  @override
  State<RootNav> createState() => _RootNavState();
}

class _RootNavState extends State<RootNav> with SingleTickerProviderStateMixin {
  int _i = 0;
  bool _small = false;
  late final AnimationController _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 200), value: 1);

  void _show(int i) {
    if (i == _i) {
      if (_small) setState(() => _small = false);
      return;
    }
    setState(() {
      _i = i;
      _small = false;
    });
    _fade.forward(from: 0.3);
  }

  bool _onScroll(UserScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n.direction == ScrollDirection.reverse && !_small && n.metrics.pixels > 40) {
      setState(() => _small = true);
    } else if (n.direction == ScrollDirection.forward && _small) {
      setState(() => _small = false);
    }
    return false;
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    final now = DateTime.now().millisecondsSinceEpoch;
    final due = l.reminders.where((r) => !r.done && r.date <= now).length;
    return PopScope(
      canPop: _i == 0,
      onPopInvokedWithResult: (did, _) {
        if (!did) _show(0);
      },
      child: Scaffold(
        extendBody: true,
        body: NotificationListener<UserScrollNotification>(
          onNotification: _onScroll,
          child: FadeTransition(
            opacity: _fade,
            child: IndexedStack(index: _i, children: const [
              AccountsScreen(),
              ReportsScreen(),
              RemindersScreen(),
              SettingsScreen(),
            ]),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: NavBar(
            selected: _i,
            collapsed: _small,
            badge: due,
            onExpand: () => setState(() => _small = false),
            onTap: _show,
            onAdd: () => openEntry(context),
            onAddLong: () => openQuick(context),
          ),
        ),
      ),
    );
  }
}
