import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/ledger.dart';
import '../l10n/tr.dart';
import '../services/export.dart' show shareText;
import '../services/staff.dart';
import 'history.dart';
import 'kit.dart';

String _canText(bool edit, bool del) => [tr('يضيف'), if (edit) tr('يعدّل'), if (del) tr('يحذف')].join(tr('، '));

String _inviteText(Worker w) => tr(
    'أهلًا {0}،\nأضفتك عاملًا في دفتر المحل. نزّل «دفتر الحسابات الذكي»، وادخل بحسابك، ثم من الإعدادات اختر «محلّ أعمل فيه» واكتب هذا الرمز:\n\n{1}',
    [w.name, w.code]);

// ───────────────────────── the owner's side ─────────────────────────

/// «عمال المحل»: who writes in the shop's book besides the owner, what each may do, and what each did.
class WorkersScreen extends StatefulWidget {
  const WorkersScreen({super.key});
  @override
  State<WorkersScreen> createState() => _WorkersScreenState();
}

class _WorkersScreenState extends State<WorkersScreen> {
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (Staff.I.demo) return;
    setState(() => _loading = true);
    await Staff.I.refreshWorkers();
    final n = await Staff.I.inbox(force: true);
    if (!mounted) return;
    setState(() => _loading = false);
    if (n > 0) toast(context, tr('دخل الدفتر {0} مما كتبه العمال', [n]));
  }

  Future<void> _edit(Worker? w) async {
    final isNew = w == null;
    final name = TextEditingController(text: w?.name ?? '');
    var edit = w?.edit ?? false, del = w?.del ?? false;
    final v = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (bc) => StatefulBuilder(
        builder: (bc, set) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(bc).viewInsets.bottom),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(isNew ? tr('عامل جديد') : tr('ما يستطيعه العامل'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                TextField(controller: name, autofocus: isNew, decoration: InputDecoration(hintText: tr('اسم العامل'), prefixIcon: const Icon(CupertinoIcons.person_fill))),
                const SizedBox(height: 10),
                GroupCard(padding: EdgeInsets.zero, children: [
                  GroupTile(
                    icon: CupertinoIcons.plus,
                    color: const Color(0xFF34C759),
                    title: tr('يضيف القيود والزبائن'),
                    subtitle: tr('دائمًا، وكل ما يضيفه يُكتب باسمه'),
                    trailing: const Icon(CupertinoIcons.checkmark_alt, color: Color(0xFF34C759)),
                  ),
                  GroupTile(
                    icon: CupertinoIcons.pencil,
                    color: const Color(0xFFFF9500),
                    title: tr('يعدّل القيود'),
                    subtitle: tr('ويبقى في السجل ما كان قبل التعديل'),
                    trailing: Switch.adaptive(value: edit, onChanged: (x) => set(() => edit = x)),
                  ),
                  GroupTile(
                    icon: CupertinoIcons.trash,
                    color: const Color(0xFFFF3B30),
                    title: tr('يحذف القيود'),
                    subtitle: tr('والمحذوف يبقى في سجلك وتستطيع إرجاعه'),
                    trailing: Switch.adaptive(value: del, onChanged: (x) => set(() => del = x)),
                  ),
                ]),
                const SizedBox(height: 16),
                Row(children: [
                  if (!isNew) ...[
                    Expanded(child: SoftButton(label: tr('أوقفه'), color: kRed, onTap: () => Navigator.pop(bc, 'stop'))),
                    const SizedBox(width: 10),
                  ],
                  Expanded(flex: 2, child: SoftButton(label: isNew ? tr('أنشئ رمزه') : tr('حفظ'), onTap: () => Navigator.pop(bc, 'save'))),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
    if (v == null || !mounted) return;
    if (v == 'stop') {
      final ok = await confirm(context, tr('إيقاف {0}', [w!.name]), tr('من هذه اللحظة لا يرى دفتر المحل ولا يكتب فيه. وما كتبه من قبل يبقى في دفترك وسجلك.'), yes: tr('أوقفه'), danger: true);
      if (!ok || !mounted) return;
      final done = await Staff.I.stop(w);
      if (mounted) toast(context, done ? tr('أُوقف العامل') : tr('تعذّر ذلك. تأكد من الإنترنت'), bad: !done);
      return;
    }
    final n = name.text.trim();
    if (n.isEmpty) {
      toast(context, tr('اكتب اسم العامل'), bad: true);
      return;
    }
    if (isNew) {
      final made = await Staff.I.invite(n, edit: edit, del: del);
      if (!mounted) return;
      if (made == null) {
        toast(context, tr('تعذّر ذلك. تأكد من الإنترنت'), bad: true);
        return;
      }
      await _showCode(made);
    } else {
      final done = await Staff.I.setCan(w, edit: edit, del: del, name: n);
      if (mounted) toast(context, done ? tr('حُفظ') : tr('تعذّر ذلك. تأكد من الإنترنت'), bad: !done);
    }
  }

  Future<void> _showCode(Worker w) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (bc) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(tr('رمز {0}', [w.name]), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                  decoration: BoxDecoration(color: kGold.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20), border: Border.all(color: kGold.withValues(alpha: 0.5))),
                  child: SelectableText('${w.code.substring(0, 4)} ${w.code.substring(4)}', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: 3)),
                ),
              ),
              const SizedBox(height: 12),
              Text(tr('أرسله إلى العامل. يدخل به مرة واحدة من جواله، ولا يصلح لغيره بعد ذلك.'),
                  textAlign: TextAlign.center, style: TextStyle(color: mutedOf(bc), height: 1.6, fontWeight: FontWeight.w500)),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: SoftButton(
                      label: tr('نسخ'),
                      soft: true,
                      icon: CupertinoIcons.doc_on_doc,
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: w.code));
                        toast(bc, tr('نُسخ الرمز'));
                      }),
                ),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: SoftButton(label: tr('أرسله للعامل'), icon: CupertinoIcons.paperplane_fill, onTap: () => shareText(_inviteText(w)))),
              ]),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Staff.I,
      builder: (context, _) {
        final ws = Staff.I.workers;
        final muted = mutedOf(context);
        int did(Worker w) => History.items.where((m) => m['w'] == w.name).length;
        return Scaffold(
          appBar: AppBar(title: Text(tr('عمال المحل')), actions: [
            if (_loading)
              const Padding(padding: EdgeInsets.all(16), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
            else
              IconButton(tooltip: tr('تحديث'), icon: const Icon(CupertinoIcons.arrow_clockwise), onPressed: _refresh),
            IconButton(tooltip: tr('عامل جديد'), icon: const Icon(CupertinoIcons.plus), onPressed: () => _edit(null)),
          ]),
          body: ListView(
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 6),
                child: Text(tr('عمالك يكتبون في دفتر المحل من جوالاتهم، كلٌّ بحسابه. أنت تحدد ما يستطيعه كل واحد، وكل ما يفعله يُكتب باسمه في سجل لا يستطيع محوه.'),
                    style: TextStyle(color: muted, height: 1.65, fontSize: 13.5)),
              ),
              if (ws.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 26, 24, 10),
                  child: Column(children: [
                    const IconSquare(CupertinoIcons.person_3_fill, size: 64, color: Color(0xFF5856D6)),
                    const SizedBox(height: 16),
                    Text(tr('لا عمال بعد'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 18),
                    SoftButton(label: tr('أضف عاملًا'), icon: CupertinoIcons.person_add_solid, onTap: () => _edit(null)),
                  ]),
                )
              else
                GroupCard(title: tr('العمال'), children: [
                  for (final w in ws)
                    InkWell(
                      onTap: () => _edit(w),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                        child: Row(children: [
                          CircleAvatar(
                            radius: 21,
                            backgroundColor: (w.joined ? const Color(0xFF34C759) : const Color(0xFF8E8E93)).withValues(alpha: 0.16),
                            child: Text(w.name.characters.first, style: TextStyle(fontWeight: FontWeight.w700, color: w.joined ? const Color(0xFF248A3D) : muted)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(w.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                              const SizedBox(height: 2),
                              Text(
                                w.joined ? '${_canText(w.edit, w.del)} • ${tr('{0} حركة', [did(w)])}' : tr('لم يدخل برمزه بعد'),
                                style: TextStyle(color: w.joined ? muted : const Color(0xFFFF9500), fontWeight: FontWeight.w500, fontSize: 12.5),
                              ),
                            ]),
                          ),
                          if (!w.joined)
                            TextButton(onPressed: () => _showCode(w), child: Text(tr('رمزه')))
                          else
                            IconButton(
                              tooltip: tr('سجل هذا العامل'),
                              icon: const Icon(CupertinoIcons.doc_text_search),
                              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => HistoryScreen(by: w.name))),
                            ),
                        ]),
                      ),
                    ),
                ]),
              if (ws.isNotEmpty)
                GroupCard(children: [
                  GroupTile(
                    icon: CupertinoIcons.doc_text_search,
                    title: tr('سجل الدفتر كله'),
                    subtitle: tr('من كتب ومن عدّل ومن حذف، ولا يُمحى منه شيء'),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HistoryScreen())),
                  ),
                ]),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                child: Text(tr('ما يكتبه العامل يدخل دفترك حين تفتح التطبيق وجوالك متصل بالإنترنت. والعامل يرى زبائن المحل وأرصدتهم، ولا يرى صندوقك ولا إعداداتك.'),
                    style: TextStyle(color: muted, height: 1.65, fontSize: 12.5)),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ───────────────────────── the worker's side ─────────────────────────

/// «محلّ أعمل فيه»: the shops he joined as a worker, and joining a new one by its code.
class WorkShopsScreen extends StatelessWidget {
  const WorkShopsScreen({super.key});

  Future<void> _join(BuildContext context) async {
    final t = await askText(context, tr('رمز المحل'), hint: tr('الرمز الذي أرسله صاحب المحل'));
    if (t == null || t.trim().isEmpty || !context.mounted) return;
    final err = await Staff.I.join(t);
    if (!context.mounted) return;
    toast(context, err ?? tr('انضممت إلى المحل'), bad: err != null);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Staff.I,
      builder: (context, _) {
        final shops = Staff.I.shops;
        return Scaffold(
          appBar: AppBar(title: Text(tr('محلّ أعمل فيه')), actions: [
            IconButton(tooltip: tr('انضم برمز'), icon: const Icon(CupertinoIcons.plus), onPressed: () => _join(context)),
          ]),
          body: ListView(
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 6),
                child: Text(tr('إن كنت تعمل في محل يستعمل هذا الدفتر، فاكتب الرمز الذي أرسله صاحبه، فتسجّل على زبائن المحل من جوالك. ودفترك الخاص يبقى لك وحدك.'),
                    style: TextStyle(color: mutedOf(context), height: 1.65, fontSize: 13.5)),
              ),
              if (shops.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 26, 24, 10),
                  child: Column(children: [
                    const IconSquare(CupertinoIcons.building_2_fill, size: 64, color: Color(0xFF30B0C7)),
                    const SizedBox(height: 18),
                    SoftButton(label: tr('انضم برمز'), icon: CupertinoIcons.number, onTap: () => _join(context)),
                  ]),
                )
              else
                GroupCard(children: [
                  for (final s in shops)
                    GroupTile(
                      icon: CupertinoIcons.building_2_fill,
                      color: const Color(0xFF30B0C7),
                      title: s.shop.isEmpty ? tr('محل') : s.shop,
                      subtitle: _canText(s.edit, s.del),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ShopDeskScreen(shop: s))),
                    ),
                ]),
            ],
          ),
        );
      },
    );
  }
}

/// The shop's customers as a worker sees them: he searches, opens one, and writes on him.
class ShopDeskScreen extends StatefulWidget {
  final Joined shop;
  const ShopDeskScreen({super.key, required this.shop});
  @override
  State<ShopDeskScreen> createState() => _ShopDeskScreenState();
}

class _ShopDeskScreenState extends State<ShopDeskScreen> {
  ShopBook? _b;
  bool _loading = true, _failed = false;
  final _q = TextEditingController();
  Joined get s => widget.shop;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final b = await Staff.I.open(s);
    if (!mounted) return;
    if (b == null && Staff.I.gone) {
      toast(context, tr('أوقفك صاحب المحل، فلم يعد الدفتر متاحًا لك'), bad: true);
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _loading = false;
      _failed = b == null;
      if (b != null) _b = b;
    });
  }

  Future<void> _newCustomer() async {
    final b = _b;
    if (b == null) return;
    final n = await askText(context, tr('زبون جديد'), hint: tr('اسم الزبون'));
    if (n == null || n.trim().isEmpty || !mounted) return;
    final same = b.accounts.where((a) => normName(a.name) == normName(n)).toList();
    if (same.isNotEmpty) {
      toast(context, tr('هذا الاسم موجود في الدفتر'));
      _open(same.first);
      return;
    }
    final id = newId();
    final ok = await Staff.I.send(s, b, {
      'k': 'acc',
      'a': {'id': id, 'name': n.trim(), 'phone': ''}
    });
    if (!mounted) return;
    if (!ok) {
      toast(context, tr('تعذّر الإرسال. تأكد من الإنترنت'), bad: true);
      return;
    }
    setState(() {});
    _open(b.accounts.firstWhere((a) => a.id == id));
  }

  void _open(Account a) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _DeskAccount(shop: s, book: _b!, acc: a))).then((_) {
        if (mounted) setState(() {});
      });

  @override
  Widget build(BuildContext context) {
    final b = _b;
    final muted = mutedOf(context);
    final k = normName(_q.text.trim());
    final list = b == null ? <Account>[] : (b.accounts.where((a) => k.isEmpty || normName(a.name).contains(k) || a.phone.contains(k)).toList()..sort((x, y) => x.name.compareTo(y.name)));
    return Scaffold(
      appBar: AppBar(title: Text(s.shop.isEmpty ? tr('محل') : s.shop), actions: [
        if (_loading)
          const Padding(padding: EdgeInsets.all(16), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
        else
          IconButton(tooltip: tr('تحديث'), icon: const Icon(CupertinoIcons.arrow_clockwise), onPressed: _load),
        IconButton(tooltip: tr('زبون جديد'), icon: const Icon(CupertinoIcons.person_add_solid), onPressed: b == null ? null : _newCustomer),
      ]),
      body: b == null
          ? Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(30),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(_failed ? tr('تعذّر فتح دفتر المحل. تأكد من الإنترنت.') : '', textAlign: TextAlign.center, style: TextStyle(color: muted, height: 1.6)),
                        const SizedBox(height: 14),
                        SoftButton(label: tr('حاول ثانية'), onTap: _load),
                      ]),
                    ),
            )
          : ListView(
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: SearchPill(controller: _q, hint: tr('ابحث عن زبون'), autofocus: false, onChanged: (_) => setState(() {})),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 2),
                  child: Text(tr('تعمل باسم «{0}» • {1}', [s.name, _canText(s.edit, s.del)]), style: TextStyle(color: muted, fontWeight: FontWeight.w500, fontSize: 12.5)),
                ),
                if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(34),
                    child: Text(k.isEmpty ? tr('لا زبائن في دفتر المحل بعد.\nأضف أول زبون من الزر في الأعلى.') : tr('لا شيء بهذا البحث'),
                        textAlign: TextAlign.center, style: TextStyle(color: muted, height: 1.8)),
                  )
                else
                  GroupCard(title: tr('{0} زبون', [list.length]), children: [
                    for (final a in list)
                      Builder(builder: (_) {
                        final bal = b.balances(a.id);
                        final main = bal.isEmpty ? null : (bal.entries.toList()..sort((x, y) => y.value.abs().compareTo(x.value.abs()))).first;
                        return InkWell(
                          onTap: () => _open(a),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
                            child: Row(children: [
                              CircleAvatar(radius: 20, backgroundColor: kGold.withValues(alpha: 0.18), child: Text(a.name.characters.first, style: TextStyle(fontWeight: FontWeight.w700, color: toneOf(context)))),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                                  if (b.waiting.contains(a.id)) Text(tr('بانتظار جوال صاحب المحل'), style: const TextStyle(color: Color(0xFFFF9500), fontSize: 12, fontWeight: FontWeight.w500)),
                                ]),
                              ),
                              if (main == null)
                                Text(tr('خالص'), style: TextStyle(color: muted, fontWeight: FontWeight.w600))
                              else
                                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                  Text(money(main.value.abs()), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: main.value > 0 ? kGreen : kRed)),
                                  Text('${main.value > 0 ? tr('عليه') : tr('له')} • ${curName(main.key)}${bal.length > 1 ? ' +${bal.length - 1}' : ''}',
                                      style: TextStyle(color: muted, fontSize: 11.5, fontWeight: FontWeight.w500)),
                                ]),
                            ]),
                          ),
                        );
                      }),
                  ]),
              ],
            ),
    );
  }
}

/// One customer of the shop on the worker's phone: his balance, his lines, and the two buttons.
class _DeskAccount extends StatefulWidget {
  final Joined shop;
  final ShopBook book;
  final Account acc;
  const _DeskAccount({required this.shop, required this.book, required this.acc});
  @override
  State<_DeskAccount> createState() => _DeskAccountState();
}

class _DeskAccountState extends State<_DeskAccount> {
  ShopBook get b => widget.book;
  Joined get s => widget.shop;
  Account get a => widget.acc;

  /// Writes a new line, or changes [old].
  Future<void> _write(int dir, {Entry? old}) async {
    final amount = TextEditingController(text: old == null ? '' : money(old.amount).replaceAll(',', ''));
    final note = TextEditingController(text: old?.note ?? '');
    var cur = old?.cur ?? (b.currencies.contains(a.cur) ? a.cur : b.defaultCur);
    var d = old?.dir ?? dir;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (bc) => StatefulBuilder(builder: (bc, set) {
        final col = d == kOwedToMe ? kGreen : kRed;
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(bc).viewInsets.bottom),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(a.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                LensTabs(items: [tr('عليه (أخذ)'), tr('له (دفع)')], selected: d == kOwedToMe ? 0 : 1, onChanged: (i) => set(() => d = i == 0 ? kOwedToMe : kIOwe)),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(color: col.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(22), border: Border.all(color: col.withValues(alpha: 0.25))),
                  child: TextField(
                    controller: amount,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 36, fontWeight: FontWeight.w700, color: col),
                    decoration: InputDecoration(
                        hintText: '0',
                        suffixText: curName(cur),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14)),
                  ),
                ),
                if (b.currencies.length > 1) ...[
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                    for (final c in b.currencies) ChoiceChip(label: Text(curName(c)), selected: c == cur, onSelected: (_) => set(() => cur = c)),
                  ]),
                ],
                const SizedBox(height: 10),
                TextField(controller: note, decoration: InputDecoration(hintText: tr('التفاصيل (اختياري)'))),
                const SizedBox(height: 16),
                SoftButton(label: old == null ? tr('سجّل') : tr('حفظ'), color: col, onTap: () => Navigator.pop(bc, true)),
              ]),
            ),
          ),
        );
      }),
    );
    if (ok != true || !mounted) return;
    final v = double.tryParse(westDigits(amount.text.trim()).replaceAll(',', ''));
    if (v == null || v <= 0) {
      toast(context, tr('اكتب المبلغ بالأرقام'), bad: true);
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final e = Entry(id: old?.id ?? newId(), acc: a.id, amount: v, dir: d, cur: cur, note: note.text.trim(), date: old?.date ?? now, created: old?.created ?? now);
    final sent = await Staff.I.send(s, b, {'k': old == null ? 'add' : 'edit', 'e': e.toJson()});
    if (!mounted) return;
    toast(context, sent ? (old == null ? tr('سُجّل، ويدخل دفتر المحل حين يفتحه صاحبه') : tr('أُرسل التعديل')) : tr('تعذّر الإرسال. تأكد من الإنترنت'), bad: !sent);
    if (sent) {
      HapticFeedback.mediumImpact();
      setState(() {});
    }
  }

  Future<void> _tap(Entry e) async {
    if (!s.edit && !s.del) {
      toast(context, tr('صاحب المحل جعلك تضيف فقط'));
      return;
    }
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (bc) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: GroupCard(padding: EdgeInsets.zero, children: [
            if (s.edit) GroupTile(icon: CupertinoIcons.pencil, color: const Color(0xFFFF9500), title: tr('تعديل القيد'), onTap: () => Navigator.pop(bc, 'edit')),
            if (s.del) GroupTile(icon: CupertinoIcons.trash, color: kRed, title: tr('حذف القيد'), onTap: () => Navigator.pop(bc, 'del')),
          ]),
        ),
      ),
    );
    if (v == null || !mounted) return;
    if (v == 'edit') {
      await _write(e.dir, old: e);
      return;
    }
    final ok = await confirm(context, tr('حذف القيد'), tr('يُحذف من دفتر المحل، ويبقى في سجل صاحب المحل باسمك.'), yes: tr('حذف'), danger: true);
    if (!ok || !mounted) return;
    final sent = await Staff.I.send(s, b, {'k': 'del', 'e': e.toJson()});
    if (!mounted) return;
    toast(context, sent ? tr('أُرسل الحذف') : tr('تعذّر الإرسال. تأكد من الإنترنت'), bad: !sent);
    if (sent) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final bal = b.balances(a.id);
    final lines = b.linesOf(a.id);
    final muted = mutedOf(context);
    return Scaffold(
      appBar: AppBar(title: Text(a.name)),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Row(children: [
            Expanded(child: SoftButton(label: tr('عليه (أخذ)'), icon: CupertinoIcons.arrow_up, color: kGreen, onTap: () => _write(kOwedToMe))),
            const SizedBox(width: 10),
            Expanded(child: SoftButton(label: tr('له (دفع)'), icon: CupertinoIcons.arrow_down, color: kRed, onTap: () => _write(kIOwe))),
          ]),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 20),
        children: [
          GroupCard(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: bal.isEmpty
                  ? Text(tr('الحساب خالص'), textAlign: TextAlign.center, style: TextStyle(color: muted, fontWeight: FontWeight.w600, fontSize: 16))
                  : Column(children: [
                      for (final e in bal.entries)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                            Text(e.value > 0 ? tr('عليه') : tr('له'), style: TextStyle(color: muted, fontWeight: FontWeight.w600)),
                            const SizedBox(width: 8),
                            Text(money(e.value.abs()), style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: e.value > 0 ? kGreen : kRed)),
                            const SizedBox(width: 6),
                            Text(curName(e.key), style: TextStyle(color: muted, fontWeight: FontWeight.w600)),
                          ]),
                        ),
                    ]),
            ),
          ]),
          if (lines.isEmpty)
            Padding(padding: const EdgeInsets.all(30), child: Text(tr('لا حركات بعد.\nاكتب أول قيد من الزرين في الأسفل.'), textAlign: TextAlign.center, style: TextStyle(color: muted, height: 1.8)))
          else
            GroupCard(title: tr('الحركات'), children: [
              for (final e in lines)
                InkWell(
                  onTap: () => _tap(e),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
                    child: Row(children: [
                      IconSquare(e.dir == kOwedToMe ? CupertinoIcons.arrow_up : CupertinoIcons.arrow_down, size: 32, color: e.dir == kOwedToMe ? const Color(0xFF34C759) : const Color(0xFFFF3B30)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(e.note.isEmpty ? (e.dir == kOwedToMe ? tr('عليه (أخذ)') : tr('له (دفع)')) : e.note, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                          Text(
                            b.waiting.contains(e.id) ? tr('بانتظار جوال صاحب المحل') : dateText(DateTime.fromMillisecondsSinceEpoch(e.date)),
                            style: TextStyle(color: b.waiting.contains(e.id) ? const Color(0xFFFF9500) : muted, fontSize: 12, fontWeight: FontWeight.w500),
                          ),
                        ]),
                      ),
                      Text('${e.dir == kOwedToMe ? '+' : '−'}${money(e.amount)}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5, color: e.dir == kOwedToMe ? kGreen : kRed)),
                      const SizedBox(width: 4),
                      Text(curName(e.cur), style: TextStyle(color: muted, fontSize: 11.5)),
                    ]),
                  ),
                ),
            ]),
        ],
      ),
    );
  }
}
