import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_localizations/flutter_localizations.dart';

import 'data/ledger.dart';
import 'l10n/tr.dart';
import 'services/bells.dart';
import 'services/account.dart' as me;
import 'services/cloud.dart';
import 'services/widgets.dart';
import 'services/staff.dart';
import 'services/ai.dart';
import 'ui/assistant.dart';
import 'ui/account_page.dart';
import 'ui/staff_ui.dart';
import 'services/links.dart';
import 'services/push.dart';
import 'services/logos.dart';
import 'ui/links_ui.dart';
import 'ui/cash_ui.dart';
import 'ui/shop_ui.dart';
import 'services/perks.dart';
import 'services/plus.dart';
import 'services/sender.dart';
import 'services/rates.dart';
import 'ui/dev_panel.dart';
import 'ui/accounts.dart';
import 'ui/entry.dart';
import 'ui/kit.dart';
import 'ui/lock.dart';
import 'ui/nav.dart';
import 'ui/rates_screen.dart';
import 'ui/reminders.dart';
import 'ui/reports.dart';
import 'ui/settings.dart';
import 'ui/sign_in.dart';
import 'ui/statement.dart';
import 'ui/welcome.dart';
import 'services/watch.dart';

bool _linksUp = false;
void _linksOnce() {
  if (_linksUp || !me.Account.I.ready) return;
  _linksUp = true;
  Links.I.load();
  Push.I.start();
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Ledger.I.load();
  await History.load();
  Ledger.I.runRepeats();
  Ledger.onPlan = Bells.I.soon;
  Bells.I.soon();
  await Logos.I.load();
  if (!Ledger.I.welcomed && Ledger.I.entries.isNotEmpty) Ledger.I.welcomed = true;
  // the website opened with «?shot=accounts&lang=en»: a made-up book, opened on one screen, to take
  // the pictures shown on the welcome pages
  await Rates.I.load();
  final q = kIsWeb ? Uri.base.queryParameters : const <String, String>{};
  if (q['shot'] != null) {
    kShot = q['shot'];
    Ledger.I.fillDemo(q['lang'] ?? 'ar');
    Ledger.I.themeMode = q['dark'] == '1' ? 2 : 1;
    Rates.I.setManual('ريال سعودي', 3.75);
    Rates.I.setManual('ريال يمني', 530);
    Ledger.I.showIn = 'دولار';
    Perks.I.shopName = const {
          'ar': 'بقالة الأمانة', 'en': "John's Market", 'ur': 'امانت جنرل اسٹور', 'hi': 'शर्मा किराना', 'bn': 'আমানত স্টোর',
          'zh': '诚信杂货店', 'tr': 'Güven Market', 'fr': 'Épicerie Martin', 'id': 'Toko Amanah'
        }[q['lang'] ?? 'ar'] ??
        '';
  }
  if (kShot == null) {
    // the home-screen widgets get the book's figures
    LedgerWidgets.init();
    // the shop's workers: what they wrote comes into the book
    Staff.I.init();
    Ai.I.init();
    // the free people and lines, and the subscription
    Ledger.onWrite = () => Plus.I.wrote();
    Plus.I.init();
    // the member's things: the statement's look and logo, and sending to the people by itself
    Perks.I.load();
    Cloud.I.start();
    Sender.I.load();
    // the agreement links: answers come back the moment the customer sends them
    me.Account.I.addListener(_linksOnce);
    _linksOnce();
    // the Apple Watch: the accounts go to it, the lines said on it come back
    Watch.I.start();
    loadDevShown();
    Ledger.onNewLine = (e) => Sender.I.afterLine(e);
    Future.delayed(const Duration(seconds: 6), () => Sender.I.onBookOpened());
  }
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
          title: tr('دفتر الحسابات الذكي'),
          debugShowCheckedModeBanner: false,
          locale: Locale(Ledger.I.lang),
          supportedLocales: [for (final l in kLangs) Locale(l.$1)],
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
          // the first open greets him; then the book (behind the lock when he set one)
          home: ListenableBuilder(
            listenable: Ledger.I,
            builder: (_, __) => Ledger.I.welcomed && kShot != 'welcome' ? (kShot != null ? const LockGate(child: RootNav()) : const AccountGate(child: LockGate(child: LinkSays(child: RootNav())))) : const WelcomeScreen(first: true),
          ),
        );
      },
    );
  }
}

/// The screen the website opens on when it takes a picture for the welcome pages.
String? kShot;

class RootNav extends StatefulWidget {
  const RootNav({super.key});
  @override
  State<RootNav> createState() => _RootNavState();
}

class _RootNavState extends State<RootNav> with SingleTickerProviderStateMixin {
  int _i = const {'reports': 1, 'reminders': 2, 'cash': 3, 'settings': 4}[kShot] ?? 0;
  bool _small = false;
  late final AnimationController _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 200), value: 1);

  @override
  void initState() {
    super.initState();
    if (kShot != null) WidgetsBinding.instance.addPostFrameCallback((_) => _openShot());
    Plus.I.addListener(_news);
    Links.I.addListener(_tick);
    // asked once, a moment after the book opens: a shop's book or his own
    if (kShot == null) {
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted) askMerchantOnce(context);
      });
    }
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  bool _newsOpen = false;

  /// A word from the developer: shown once, when it comes.
  void _news() {
    final t = Plus.I.news;
    if (t.isEmpty || _newsOpen || !mounted) return;
    _newsOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(tr('من دفتر الحسابات')),
          content: Text(t, style: const TextStyle(height: 1.7, fontWeight: FontWeight.w500)),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('حسنًا')))],
        ),
      );
      await Plus.I.newsSeen();
      _newsOpen = false;
    });
  }

  /// For the pictures: opens the screen asked for over the book.
  void _openShot() {
    final l = Ledger.I;
    final na = l.accounts.length > 2 ? l.accounts[2] : l.accounts.first;
    final nav = Navigator.of(context);
    switch (kShot) {
      case 'statement':
        nav.push(MaterialPageRoute(builder: (_) => StatementScreen(accId: na.id)));
      case 'entry':
        nav.push(MaterialPageRoute(builder: (_) => EntryScreen(acc: na, dir: kOwedToMe)));
      case 'quick':
        openQuick(context, text: tr('عند ناصر 50 دولار حق الباقة').replaceAll(tr('ناصر'), na.name));
      case 'shop':
        nav.push(MaterialPageRoute(builder: (_) => const ShopScreen()));
      case 'pays':
        nav.push(MaterialPageRoute(builder: (_) => const PayWaysScreen()));
      case 'rates':
        nav.push(MaterialPageRoute(builder: (_) => const RatesScreen()));
      case 'assistant':
        Ai.I.demo = true;
        nav.push(MaterialPageRoute(builder: (_) => const AssistantScreen()));
      case 'account':
        nav.push(MaterialPageRoute(builder: (_) => const AccountPage()));
      case 'quickai':
        Ai.I.demo = true;
        openQuick(context, text: Uri.base.queryParameters['q'] ?? 'عند \u200fأخي ناصر \$500 حق الغداء');
      case 'workers':
        Staff.I.demo = true;
        final nm = kDemoNames[l.lang] ?? kDemoNames['ar']!;
        Staff.I.workers
          ..clear()
          ..addAll([
            Worker(code: 'K7MX42PA', name: nm[0], edit: true, del: false, uid: 'a'),
            Worker(code: 'R3TN98QW', name: nm[1], edit: true, del: true, uid: 'b'),
            Worker(code: 'H5ZC27LD', name: nm[4 % nm.length]),
          ]);
        nav.push(MaterialPageRoute(builder: (_) => const WorkersScreen()));
      case 'desk':
        Staff.I.demo = true;
        nav.push(MaterialPageRoute(builder: (_) => ShopDeskScreen(shop: Joined(code: 'K7MX42PA', owner: 'x', shop: tr('بقالة الأمانة'), name: (kDemoNames[l.lang] ?? kDemoNames['ar']!)[0], edit: true))));
    }
  }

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
    Plus.I.removeListener(_news);
    Links.I.removeListener(_tick);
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
              CashScreen(),
              SettingsScreen(),
            ]),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: NavBar(
            selected: _i,
            collapsed: _small,
            badge: due + Links.I.waitingCount,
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
