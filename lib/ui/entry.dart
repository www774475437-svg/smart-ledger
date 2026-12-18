import '../services/ai.dart';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../data/ledger.dart';
import '../data/smart.dart';
import '../services/export.dart';
import '../services/voice.dart';
import '../services/whisper.dart';
import '../l10n/tr.dart';
import 'kit.dart';
import '../services/plus.dart';
import 'plus_screen.dart';
import 'statement.dart';
import 'voice_setup.dart';

/// Opens the page that writes a line (or changes one).
Future<void> openEntry(BuildContext c, {Account? acc, Entry? edit, int? dir, Understood? from}) async {
  // a new line needs the subscription once the free ones are used; changing an old one never does
  if (edit == null && !await mayWrite(c)) return;
  if (!c.mounted) return;
  await Navigator.of(c).push(MaterialPageRoute(builder: (_) => EntryScreen(acc: acc, edit: edit, dir: dir, from: from)));
}

/// Picks one of his accounts from a list with a search box.
Future<Account?> pickAccount(BuildContext c, {String? except, String? title}) {
  title ??= tr('اختر الحساب');
  return showModalBottomSheet<Account>(
    context: c,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _AccountPicker(except: except, title: title!),
  );
}

class _AccountPicker extends StatefulWidget {
  final String? except;
  final String title;
  const _AccountPicker({this.except, required this.title});
  @override
  State<_AccountPicker> createState() => _AccountPickerState();
}

class _AccountPickerState extends State<_AccountPicker> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    final k = normName(q);
    final list = l.accountsIn(null).where((a) => a.id != widget.except && (k.isEmpty || normName(a.name).contains(k))).toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.78,
      child: Column(children: [
        SizedBox(height: 10),
        Container(width: 40, height: 5, decoration: BoxDecoration(color: mutedOf(context).withValues(alpha: 0.4), borderRadius: BorderRadius.circular(3))),
        Padding(padding: const EdgeInsets.all(14), child: Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            autofocus: false,
            onChanged: (v) => setState(() => q = v),
            decoration: InputDecoration(hintText: tr('ابحث عن اسم'), prefixIcon: Icon(Icons.search_rounded)),
          ),
        ),
        SizedBox(height: 8),
        Expanded(
          child: list.isEmpty
              ? Center(child: Text(tr('لا يوجد حساب بهذا الاسم'), style: TextStyle(color: mutedOf(context))))
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final a = list[i];
                    final b = l.mainBalance(a);
                    return ListTile(
                      leading: NameCircle(a.name, size: 40),
                      title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(l.group(a.groupId)?.name ?? '', style: TextStyle(color: mutedOf(context), fontSize: 12.5)),
                      trailing: Text('${money(b.$2.abs())} ${curName(b.$1)}',
                          style: TextStyle(fontWeight: FontWeight.w700, color: b.$2 > 0 ? kGreen : (b.$2 < 0 ? kRed : mutedOf(context)))),
                      onTap: () => Navigator.pop(context, a),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

class EntryScreen extends StatefulWidget {
  final Account? acc;
  final Entry? edit;
  final int? dir;
  final Understood? from;
  const EntryScreen({super.key, this.acc, this.edit, this.dir, this.from});
  @override
  State<EntryScreen> createState() => _EntryScreenState();
}

class _EntryScreenState extends State<EntryScreen> {
  final _name = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _amountFocus = FocusNode();
  int _dir = kOwedToMe;
  late String _cur;
  DateTime _date = DateTime.now();
  bool _dateTouched = false;
  Uint8List? _photo;
  bool _photoChanged = false;
  String? _groupId;
  bool _nameFocused = false;

  Ledger get l => Ledger.I;
  bool get _editing => widget.edit != null;

  @override
  void initState() {
    super.initState();
    _cur = l.defaultCur;
    final e = widget.edit;
    if (e != null) {
      _name.text = l.account(e.acc)?.name ?? '';
      _amount.text = _plain(e.amount);
      _note.text = e.note;
      _dir = e.dir;
      _cur = e.cur;
      _date = DateTime.fromMillisecondsSinceEpoch(e.date);
      _dateTouched = true;
      if (e.photo != null) {
        Photos.get(e.id).then((b) {
          if (mounted) setState(() => _photo = b);
        });
      }
    } else {
      final a = widget.acc;
      if (a != null) {
        _name.text = a.name;
        _cur = a.cur;
      }
      if (widget.dir != null) _dir = widget.dir!;
      final u = widget.from;
      if (u != null) {
        _name.text = u.name;
        if (u.amount != null) _amount.text = _plain(u.amount!);
        if (u.dir != null) _dir = u.dir!;
        if (u.cur != null) _cur = u.cur!;
        _note.text = u.note;
      }
    }
    if (!l.currencies.contains(_cur)) l.currencies.add(_cur);
    _groupId = l.groups.first.id;
    _name.addListener(() => setState(() {}));
    _amount.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _note.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  String _plain(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  double? get _value {
    final t = _amount.text.trim();
    if (t.isEmpty) return null;
    return calc(t);
  }

  Account? get _account => widget.edit != null ? l.account(widget.edit!.acc) : l.findByName(_name.text);

  Future<void> _save({bool another = false}) async {
    final name = _name.text.trim();
    final v = _value;
    if (name.isEmpty) {
      toast(context, tr('اكتب اسم الحساب'), bad: true);
      return;
    }
    if (v == null || v <= 0) {
      toast(context, tr('اكتب المبلغ'), bad: true);
      return;
    }
    final amount = (v * 100).roundToDouble() / 100;
    var acc = _account;
    if (!_editing && acc != null && l.looksRepeated(acc.id, amount, _dir, _cur)) {
      final go = await confirm(context, tr('قيد مكرر؟'), tr('كتبت هذا المبلغ نفسه لـ{0} قبل دقائق. هل تريد تسجيله مرة أخرى؟', [acc.name]), yes: tr('سجّله'));
      if (!go || !mounted) return;
    }
    if (acc == null) {
      // a new person: beyond the free ones he needs the subscription
      if (!await mayAddPerson(context) || !mounted) return;
      acc = l.addAccount(name, groupId: _groupId, cur: _cur);
    }
    final when = _dateTouched ? _date : DateTime.now();
    Entry e;
    if (_editing) {
      e = widget.edit!;
      final before = e.toJson();
      e
        ..amount = amount
        ..dir = _dir
        ..cur = _cur
        ..note = _note.text.trim()
        ..date = when.millisecondsSinceEpoch;
      if (_photoChanged) e.photo = _photo == null ? null : '1';
      History.add('edit', e.acc, e: e.toJson(), before: before);
      l.touch();
    } else {
      e = l.addEntry(acc: acc.id, amount: amount, dir: _dir, cur: _cur, note: _note.text, date: when.millisecondsSinceEpoch, photo: _photo == null ? null : '1');
    }
    if (_photoChanged || (!_editing && _photo != null)) {
      if (_photo == null) {
        await Photos.remove(e.id);
      } else {
        await Photos.put(e.id, _photo!);
      }
    }
    HapticFeedback.mediumImpact();
    if (!mounted) return;
    // the ceiling of the account: a word when it is passed
    final lim = acc.limit;
    final bal = l.balances(acc.id)[acc.cur] ?? 0;
    if (lim != null && lim > 0 && bal > lim) {
      toast(context, tr('تجاوز {0} سقف حسابه: {1} من {2}', [acc.name, money(bal), money(lim)]), bad: true);
    } else {
      final b = l.balances(acc.id)[_cur] ?? 0;
      toast(context, b == 0 ? tr('تم الحفظ، والحساب خالص') : tr('تم الحفظ • {0} {1} {2}', [balanceWords(b), money(b.abs()), _cur]));
    }
    if (!_editing) Ledger.onNewLine?.call(e);
    if (another) {
      setState(() {
        _amount.clear();
        _note.clear();
        _photo = null;
        _photoChanged = false;
        _dateTouched = false;
        _date = DateTime.now();
      });
      _amountFocus.requestFocus();
    } else if (widget.from != null) {
      // written as one speaks: he goes straight to that account's statement to see it landed right
      final id = acc.id;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => StatementScreen(accId: id)));
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _delete() async {
    final e = widget.edit!;
    final ok = await confirm(context, tr('حذف القيد'), e.link != null ? tr('هذا قيد تحويل، وسيُحذف معه القيد المقابل في الحساب الآخر.') : tr('هل تريد حذف هذا القيد؟'),
        yes: tr('احذف'), danger: true);
    if (!ok) return;
    l.deleteEntry(e);
    if (e.photo != null) Photos.remove(e.id);
    if (mounted) {
      toast(context, tr('حُذف القيد'));
      Navigator.of(context).pop();
    }
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (d == null) return;
    setState(() {
      _date = DateTime(d.year, d.month, d.day, _date.hour, _date.minute);
      _dateTouched = true;
    });
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_date));
    if (t == null) return;
    setState(() {
      _date = DateTime(_date.year, _date.month, _date.day, t.hour, t.minute);
      _dateTouched = true;
    });
  }

  void _op(String s) {
    final t = _amount.text;
    final sel = _amount.selection;
    final at = sel.isValid ? sel.start : t.length;
    final end = sel.isValid ? sel.end : t.length;
    _amount.value = TextEditingValue(text: t.replaceRange(at, end, s), selection: TextSelection.collapsed(offset: at + s.length));
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final tone = _dir > 0 ? kGreen : kRed;
    final acc = _account;
    final isNew = !_editing && _name.text.trim().isNotEmpty && acc == null;
    final k = normName(_name.text);
    final like = k.isEmpty ? const <Account>[] : accountsLike(_name.text, l);
    final matches = (!_editing && (_nameFocused || (acc == null && like.isNotEmpty)))
        ? l.accountsIn(null)
            .where((a) => k.isEmpty || ((normName(a.name).contains(k) || like.contains(a)) && normName(a.name) != k))
            .take(8)
            .toList()
        : <Account>[];
    final v = _value;
    final showCalc = hasOperator(_amount.text);
    final notes = l.noteChips(acc?.id);
    final bal = acc == null ? 0.0 : (l.balances(acc.id)[_cur] ?? 0);
    final after = (v ?? 0) * _dir + bal - (_editing && widget.edit!.cur == _cur ? widget.edit!.signed : 0);

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? tr('تعديل القيد') : tr('قيد جديد')),
        actions: [
          if (_editing) IconButton(tooltip: tr('حذف'), onPressed: _delete, icon: const Icon(Icons.delete_outline_rounded, color: kRed)),
          if (!_editing) IconButton(tooltip: tr('اكتب كما تتكلم'), onPressed: () => openQuick(context, replace: true), icon: const Icon(Icons.lightbulb_outline_rounded)),
          const SizedBox(width: 6),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 6, 16, 30),
        children: [
          // which way the money goes
          LensTabs(
            items: [tr('عنده لي'), tr('عندي له')],
            selected: _dir > 0 ? 0 : 1,
            tones: const [kGreen, kRed],
            height: 52,
            onChanged: (i) => setState(() => _dir = i == 0 ? kOwedToMe : kIOwe),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(8, 8, 8, 4),
            child: Text(_dir > 0 ? tr('المبلغ دَين لك عنده (أعطيته، أو دفعت عنه)') : tr('المبلغ دَين عليك له (أعطاك، أو دفع عنك)'),
                textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), fontSize: 13)),
          ),
          SizedBox(height: 8),

          // the account
          Focus(
            onFocusChange: (f) => setState(() => _nameFocused = f),
            child: TextField(
              controller: _name,
              enabled: !_editing && widget.acc == null,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _amountFocus.requestFocus(),
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                hintText: tr('اسم الحساب'),
                prefixIcon: Padding(
                  padding: const EdgeInsets.all(8),
                  child: _name.text.trim().isEmpty ? const Icon(Icons.person_rounded) : NameCircle(_name.text, size: 30),
                ),
                suffixIcon: (!_editing && widget.acc == null)
                    ? IconButton(
                        tooltip: tr('اختر من حساباتك'),
                        icon: const Icon(Icons.contacts_rounded),
                        onPressed: () async {
                          final a = await pickAccount(context);
                          if (a != null) {
                            _name.text = a.name;
                            setState(() => _cur = a.cur);
                            _amountFocus.requestFocus();
                          }
                        })
                    : null,
              ),
            ),
          ),
          if (matches.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final a in matches)
                  ActionChip(
                    avatar: NameCircle(a.name, size: 22),
                    label: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    shape: const StadiumBorder(),
                    onPressed: () {
                      _name.text = a.name;
                      setState(() => _cur = a.cur);
                      _amountFocus.requestFocus();
                    },
                  ),
              ]),
            ),
          if (acc != null && bal != 0)
            Padding(
              padding: EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Text(tr('رصيده الآن: {0} {1} {2}', [balanceWords(bal), money(bal.abs()), _cur]),
                  style: TextStyle(color: bal > 0 ? kGreen : kRed, fontWeight: FontWeight.w600, fontSize: 13.5)),
            ),
          if (isNew) ...[
            Padding(
              padding: EdgeInsets.fromLTRB(8, 12, 8, 8),
              child: Row(children: [
                Icon(Icons.person_add_alt_1_rounded, size: 18, color: toneOf(context)),
                SizedBox(width: 6),
                Text(tr('حساب جديد، في مجموعة:'), style: TextStyle(color: toneOf(context), fontWeight: FontWeight.w600)),
              ]),
            ),
            Pills<String>(
              values: [for (final g in l.groups) g.id],
              selected: _groupId ?? l.groups.first.id,
              label: (id) => l.group(id)?.name ?? '',
              onChanged: (id) => setState(() => _groupId = id),
            ),
          ],
          SizedBox(height: 14),

          // the amount, with a calculator in it
          Container(
            padding: EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: tone.withValues(alpha: 0.35), width: 1.2),
            ),
            child: Column(children: [
              TextField(
                controller: _amount,
                focusNode: _amountFocus,
                autofocus: widget.acc != null && !_editing,
                textAlign: TextAlign.center,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩.,٫+\-×÷*/()% ]'))],
                style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: tone),
                decoration: InputDecoration(
                  hintText: '0',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintStyle: TextStyle(fontSize: 34, color: tone.withValues(alpha: 0.3), fontWeight: FontWeight.w700),
                ),
              ),
              if (showCalc)
                Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: Text(v == null ? tr('العملية غير مكتملة') : '= ${money(v)}',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: v == null ? mutedOf(context) : toneOf(context))),
                ),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (final o in ['+', '−', '×', '÷', '(', ')'])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Pulse(
                      child: Material(
                        color: dark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF3F0E8),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => _op(o == '−' ? '-' : o),
                          child: SizedBox(width: 42, height: 42, child: Center(child: Text(o, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)))),
                        ),
                      ),
                    ),
                  ),
              ]),
            ]),
          ),
          SizedBox(height: 12),

          // the currency
          Pills<String>(
            values: l.currencies,
            selected: _cur,
            label: curName,
            onChanged: (c) => setState(() => _cur = c),
          ),
          SizedBox(height: 14),

          // what it was for
          TextField(
            controller: _note,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(hintText: tr('التفاصيل (اختياري)'), prefixIcon: const Icon(CupertinoIcons.text_alignright)),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: notes.length + 1,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, i) => i == notes.length
                    // his own words: add, change, order, or hide
                    ? ActionChip(
                        avatar: Icon(CupertinoIcons.line_horizontal_3, size: 17, color: toneOf(context)),
                        label: Text(tr('عباراتي'), style: TextStyle(fontSize: 13, height: 1.2, fontWeight: FontWeight.w700, color: toneOf(context))),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: StadiumBorder(side: BorderSide(color: kGold.withValues(alpha: 0.6))),
                        onPressed: () async {
                          await editMyNotes(context, acc?.id);
                          if (mounted) setState(() {});
                        },
                      )
                    : ActionChip(
                        label: Text(notes[i], maxLines: 1, softWrap: false, style: const TextStyle(fontSize: 13, height: 1.2)),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: const StadiumBorder(),
                        onPressed: () => setState(() => _note.text = notes[i]),
                      ),
              ),
            ),
          ),
          SizedBox(height: 14),

          // when, and the picture of the receipt
          Row(children: [
            Expanded(child: _chip(Icons.calendar_month_rounded, dateText(_date), _pickDate)),
            SizedBox(width: 8),
            Expanded(child: _chip(Icons.schedule_rounded, _dateTouched ? timeText(_date) : tr('الآن'), _pickTime)),
            if (!kIsWeb) ...[
              SizedBox(width: 8),
              Builder(builder: (bc) => _chip(Icons.photo_camera_rounded, _photo == null ? tr('صورة') : tr('تغيير'), () async {
                    await _pickPhotoFrom(bc);
                  })),
            ],
          ]),
          if (_photo != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Stack(children: [
                GestureDetector(
                  onTap: () => showPhoto(context, _photo!),
                  child: ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.memory(_photo!, height: 160, width: double.infinity, fit: BoxFit.cover)),
                ),
                PositionedDirectional(
                  top: 8,
                  end: 8,
                  child: GlassCircle(Icons.close_rounded, size: 36, onTap: () => setState(() {
                        _photo = null;
                        _photoChanged = true;
                      })),
                ),
              ]),
            ),
          if (acc != null && v != null && v > 0)
            Padding(
              padding: EdgeInsets.fromLTRB(8, 16, 8, 0),
              child: Text(after == 0 ? tr('بعد الحفظ يصير الحساب خالصًا') : tr('بعد الحفظ: {0} {1} {2}', [balanceWords(after), money(after.abs()), _cur]),
                  textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600)),
            ),
          SizedBox(height: 22),
          SoftButton(label: _editing ? tr('حفظ التعديل') : tr('حفظ'), icon: CupertinoIcons.checkmark_alt, color: tone, onTap: () => _save()),
          if (!_editing) ...[
            SizedBox(height: 10),
            SoftButton(label: tr('حفظ وكتابة قيد آخر'), icon: CupertinoIcons.plus_rectangle_on_rectangle, soft: true, onTap: () => _save(another: true)),
          ],
        ],
      ),
    );
  }

  Future<void> _pickPhotoFrom(BuildContext bc) async {
    final src = await showGlassMenuFrom<ImageSource>(bc, [
      MenuItem(ImageSource.camera, tr('التقط صورة'), Icons.photo_camera_rounded),
      MenuItem(ImageSource.gallery, tr('من الصور'), Icons.photo_library_rounded),
    ]);
    if (src == null) return;
    try {
      final x = await ImagePicker().pickImage(source: src, maxWidth: 1100, imageQuality: 60);
      if (x == null) return;
      final b = await x.readAsBytes();
      setState(() {
        _photo = b;
        _photoChanged = true;
      });
    } catch (_) {
      if (mounted) toast(context, tr('تعذّر فتح الكاميرا أو الصور'), bad: true);
    }
  }

  Widget _chip(IconData icon, String text, VoidCallback onTap) {
    final dark = isDark(context);
    return Pulse(
      child: Material(
        color: dark ? Colors.white.withValues(alpha: 0.07) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 19, color: toneOf(context)),
              const SizedBox(width: 6),
              Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The picture of a receipt, big, to look at closely.
void showPhoto(BuildContext c, Uint8List bytes) {
  showDialog(
    context: c,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(12),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        InteractiveViewer(maxScale: 5, child: Image.memory(bytes, fit: BoxFit.contain)),
        PositionedDirectional(top: 10, end: 10, child: GlassCircle(Icons.close_rounded, size: 40, onTap: () => Navigator.pop(ctx))),
      ]),
    ),
  );
}

// ───────────────────────── writing as one speaks ─────────────────────────

/// A box where he writes the line as he would say it: «عند ناصر 50 دولار حق الباقة».
Future<void> openQuick(BuildContext c, {bool replace = false, String? text}) async {
  if (!await mayWrite(c)) return;
  if (!c.mounted) return;
  final r = await showModalBottomSheet<Understood>(
    context: c,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _QuickSheet(text: text),
  );
  if (r == null || !c.mounted) return;
  final nav = Navigator.of(c);
  if (replace) nav.pop();
  nav.push(MaterialPageRoute(builder: (_) => EntryScreen(from: r)));
}

class _QuickSheet extends StatefulWidget {
  final String? text;
  const _QuickSheet({this.text});
  @override
  State<_QuickSheet> createState() => _QuickSheetState();
}

class _QuickSheetState extends State<_QuickSheet> {
  final _t = TextEditingController();
  Understood? _u;
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    final t = widget.text;
    if (t != null) {
      _t.text = t;
      _u = understand(t, Ledger.I);
    }
  }

  @override
  void dispose() {
    Voice.I.stop();
    if (Whisper.I.recording) Whisper.I.stopAndWrite('small').catchError((_) => '');
    _t.dispose();
    super.dispose();
  }

  void _read(String v) => setState(() {
        _u = v.trim().isEmpty ? null : understand(v, Ledger.I);
        _rest = [];
        _byAi = false;
      });

  /// The other lines of the same sentence, when he said several («… وكذلك أضف عنده 70 دولار»).
  List<Understood> _rest = [];

  bool _asking = false, _byAi = false;

  /// The model reads the line: for names said another way, dialect, and what the book missed.
  Future<void> _askAi() async {
    final text = _t.text.trim();
    if (text.isEmpty || _asking) return;
    final left = Ai.I.smartLeft;
    if (left != null && left <= 0) {
      toast(context, tr('انتهت تجارب الذكاء الاصطناعي لهذا الشهر ({0}). العضو يستعمله بلا حد.', [Plus.aiSmartFree]), bad: true);
      await showPlus(context);
      return;
    }
    setState(() => _asking = true);
    final got = await Ai.I.understandLine(text);
    final u = got == null ? null : got.first;
    if (!mounted) return;
    setState(() {
      _asking = false;
      if (got != null) _rest = got.sublist(1);
      if (u != null) {
        // what the book itself read stays where the model left a gap
        final old = _u;
        u.amount ??= old?.amount;
        u.dir ??= old?.dir;
        u.cur ??= old?.cur;
        _u = u;
        _byAi = true;
      }
    });
    if (u == null) toast(context, tr('تعذّر الجواب الآن. تأكد من الإنترنت وحاول بعد قليل.'), bad: true);
  }

  bool _writing = false;

  /// A line may be saved when it is whole and its account is settled.
  bool _may(Understood x) => x.ready && (x.account != null || x.choices.isEmpty);

  Future<void> _write() async {
    final first = _u;
    if (first == null) return;
    final all = [first, ..._rest];
    if (!all.every(_may)) return;
    final l = Ledger.I;
    Account? shown;
    var cur = '';
    for (final u in all) {
      var found = u.account ?? l.findByName(u.name);
      if (found == null) {
        if (!await mayAddPerson(context) || !mounted) return;
        found = l.addAccount(u.name);
      }
      final c = u.cur ?? found.cur;
      final e = l.addEntry(acc: found.id, amount: u.amount!, dir: u.dir!, cur: c, note: u.note);
      Ledger.onNewLine?.call(e);
      Plus.I.used('smart');
      if (shown == null) {
        shown = found;
        cur = c;
      }
    }
    if (!mounted || shown == null) return;
    final acc = shown;
    HapticFeedback.mediumImpact();
    final b = l.balances(acc.id)[cur] ?? 0;
    toast(
        context,
        all.length > 1
            ? tr('سُجّلت {0} قيود', [all.length])
            : tr('سُجّل لـ{0} • {1}', [acc.name, b == 0 ? tr('الحساب خالص') : '${balanceWords(b)} ${money(b.abs())} ${curName(cur)}']));
    // straight to that account's statement, to see the line landed in the right place
    final nav = Navigator.of(context);
    nav.pop();
    nav.push(MaterialPageRoute(builder: (_) => StatementScreen(accId: acc.id)));
  }

  /// He speaks the line; the words are written in the box (with the strong recognition, when he chose it).
  Future<void> _mic() async {
    final l = Ledger.I;
    // the first time: he chooses how his voice is heard
    if (l.voiceMode.isEmpty && Whisper.supported) {
      final go = await askVoiceMode(context);
      if (!go || !mounted) return;
    }
    final strong = l.voiceMode == 'whisper' ? await Whisper.I.installedKind() : null;
    if (!mounted) return;
    if (strong != null) {
      if (Whisper.I.recording) {
        setState(() {
          _listening = false;
          _writing = true;
        });
        final t = await Whisper.I.stopAndWrite(strong).catchError((_) => '');
        if (!mounted) return;
        setState(() => _writing = false);
        if (t.isEmpty) {
          toast(context, tr('لم أسمع كلامًا واضحًا، حاول مرة أخرى'), bad: true);
          return;
        }
        _t.text = t;
        _t.selection = TextSelection.collapsed(offset: t.length);
        _read(t);
        return;
      }
      HapticFeedback.mediumImpact();
      final err = await Whisper.I.start();
      if (!mounted) return;
      if (err != null) {
        toast(context, err, bad: true);
        return;
      }
      setState(() => _listening = true);
      return;
    }
    if (_listening) {
      await Voice.I.stop();
      setState(() => _listening = false);
      return;
    }
    HapticFeedback.mediumImpact();
    final ok = await Voice.I.start((words, done) {
      if (!mounted) return;
      _t.text = words;
      _t.selection = TextSelection.collapsed(offset: words.length);
      _read(words);
      if (done) setState(() => _listening = false);
    });
    if (!mounted) return;
    if (!ok) {
      toast(context, tr('تعذّر تشغيل الميكروفون، اسمح للتطبيق به من إعدادات الجوال'), bad: true);
      return;
    }
    setState(() => _listening = true);
  }

  @override
  Widget build(BuildContext context) {
    final u = _u;
    final mq = MediaQuery.of(context);
    Widget line(IconData i, String k, String v, {Color? c}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Icon(i, size: 19, color: mutedOf(context)),
            const SizedBox(width: 8),
            SizedBox(width: 70, child: Text(k, style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w500))),
            Expanded(child: Text(v.isEmpty ? '—' : v, style: TextStyle(fontWeight: FontWeight.w700, color: c))),
          ]),
        );
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(18, 10, 18, 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Center(
              child: Container(
                  width: 40, height: 5, decoration: BoxDecoration(color: mutedOf(context).withValues(alpha: 0.4), borderRadius: BorderRadius.circular(3)))),
          SizedBox(height: 14),
          Row(children: [
            IconSquare(Icons.lightbulb_rounded, color: kGoldDeep, size: 38),
            SizedBox(width: 10),
            Expanded(child: Text(tr('اكتب كما تتكلم'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700))),
          ]),
          SizedBox(height: 6),
          Text(tr('اكتب أو تكلّم، مثل: «عند ناصر 50 دولار حق الباقة» أو «أعطاني صالح 200 سعودي» أو «محمد سدد 100».'),
              style: TextStyle(color: mutedOf(context), height: 1.6, fontSize: 13.5)),
          SizedBox(height: 12),
          TextField(
            controller: _t,
            autofocus: true,
            minLines: 2,
            maxLines: 4,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500, height: 1.5),
            decoration: InputDecoration(
              hintText: _writing ? tr('يكتب ما قلته…') : (_listening ? tr('تكلّم الآن، ثم اضغط إيقاف') : tr('اكتب هنا، أو اضغط الميكروفون وتكلّم')),
              suffixIcon: Padding(
                padding: const EdgeInsets.all(6),
                child: Pulse(
                  low: 0.88,
                  child: Material(
                    color: _listening ? kRed : toneOf(context).withValues(alpha: 0.14),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _writing ? null : _mic,
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: _writing
                            ? Padding(padding: const EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2.4, color: toneOf(context)))
                            : Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded, color: _listening ? Colors.white : toneOf(context)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            onChanged: _read,
          ),
          if (u != null && u.account == null && u.choices.isNotEmpty) ...[
            SizedBox(height: 12),
            Text(u.choices.length == 1 ? tr('هل تقصد؟') : tr('يوجد أكثر من حساب بهذا الاسم، أيّهم تقصد؟'),
                style: const TextStyle(fontWeight: FontWeight.w700, color: kGoldDeep)),
            SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final a in u.choices)
                ActionChip(
                  avatar: NameCircle(a.name, size: 22),
                  label: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  shape: const StadiumBorder(),
                  onPressed: () => setState(() {
                    u.account = a;
                    u.newName = null;
                  }),
                ),
              ActionChip(
                avatar: Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: Text(tr('حساب جديد: {0}', [u.newName ?? ''])),
                shape: const StadiumBorder(),
                onPressed: () => setState(() => u.choices = const []),
              ),
            ]),
          ],
          if (u != null) ...[
            for (final (i, x) in [u, ..._rest].indexed) ...[
              SizedBox(height: 12),
              Container(
                padding: EdgeInsets.all(14),
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(22)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (_rest.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(tr('القيد {0}', [i + 1]), style: TextStyle(color: toneOf(context), fontWeight: FontWeight.w700, fontSize: 13)),
                    ),
                  line(Icons.person_rounded, tr('الحساب'), x.account != null ? x.name : (x.name.isEmpty ? '' : tr('{0} (جديد)', [x.name]))),
                  line(Icons.payments_rounded, tr('المبلغ'), x.amount == null ? '' : '${money(x.amount!)} ${curName(x.cur ?? (x.account?.cur ?? Ledger.I.defaultCur))}'),
                  line(Icons.swap_vert_rounded, tr('الاتجاه'), x.dir == null ? '' : (x.dir! > 0 ? tr('عنده لي') : tr('عندي له')),
                      c: x.dir == null ? null : (x.dir! > 0 ? kGreen : kRed)),
                  line(Icons.notes_rounded, tr('التفاصيل'), x.note),
                ]),
              ),
            ],
            if (!u.ready)
              Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                    u.name.isEmpty
                        ? tr('لم أعرف الاسم، اكتبه بعد «عند» أو «من».')
                        : (u.amount == null ? tr('لم أجد المبلغ.') : tr('لم أعرف هل هو «عنده لي» أم «عندي له»، اختره في الصفحة التالية.')),
                    style: const TextStyle(color: kGoldDeep, fontWeight: FontWeight.w600, fontSize: 13)),
              ),
          ],
          if (Ai.I.on && _t.text.trim().length > 3) ...[
            SizedBox(height: 12),
            ListenableBuilder(
              listenable: Listenable.merge([Ai.I, Plus.I]),
              builder: (context, _) {
                final left = Ai.I.smartLeft;
                return Material(
                  color: const Color(0xFFAF52DE).withValues(alpha: isDark(context) ? 0.22 : 0.10),
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: _asking ? null : _askAi,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      child: Row(children: [
                        _asking
                            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFFAF52DE)))
                            : Icon(_byAi ? CupertinoIcons.checkmark_seal_fill : CupertinoIcons.lightbulb_fill, color: const Color(0xFFAF52DE), size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(_asking ? tr('يفهم الجملة…') : (_byAi ? tr('فهمها الذكاء الاصطناعي، راجعها ثم سجّل') : tr('افهمها بالذكاء الاصطناعي')),
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                            if (!_asking && !_byAi)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(tr('إن لم تُفهم جملتك كما تريد اضغط هنا: يقرؤها الذكاء الاصطناعي فيعرف الاسم والمبلغ والعملة، ويفصل القيود إن قلت أكثر من قيد.'),
                                    style: TextStyle(color: mutedOf(context), fontSize: 11.5, height: 1.5, fontWeight: FontWeight.w500)),
                              ),
                          ]),
                        ),
                        if (left != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(color: const Color(0xFFAF52DE).withValues(alpha: 0.16), borderRadius: BorderRadius.circular(11)),
                            child: Text(tr('بقي {0}', [left]), style: const TextStyle(color: Color(0xFFAF52DE), fontWeight: FontWeight.w700, fontSize: 12)),
                          ),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ],
          SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: SoftButton(
                label: _rest.isEmpty ? tr('سجّل الآن') : tr('سجّل القيود ({0})', [_rest.length + 1]),
                icon: Icons.check_rounded,
                color: u?.dir == null ? null : (u!.dir! > 0 ? kGreen : kRed),
                onTap: (u != null && [u, ..._rest].every(_may)) ? _write : null,
              ),
            ),
            SizedBox(width: 10),
            Expanded(child: SoftButton(label: tr('راجع وعدّل'), icon: Icons.edit_rounded, soft: true, onTap: () => Navigator.pop(context, u ?? Understood()))),
          ]),
        ]),
      ),
    );
  }
}

// ───────────────────────── moving money between two accounts ─────────────────────────

Future<void> openTransfer(BuildContext c, {Account? from}) =>
    Navigator.of(c).push(MaterialPageRoute(builder: (_) => TransferScreen(from: from)));

class TransferScreen extends StatefulWidget {
  final Account? from;
  const TransferScreen({super.key, this.from});
  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  Account? _from, _to;
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late String _cur = Ledger.I.defaultCur;
  DateTime _date = DateTime.now();

  @override
  void initState() {
    super.initState();
    _from = widget.from;
    if (_from != null) _cur = _from!.cur;
    _amount.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Widget _side(String label, Account? a, VoidCallback onTap) {
    final l = Ledger.I;
    final b = a == null ? null : l.balances(a.id)[_cur] ?? 0;
    return Pulse(
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.all(14),
            child: Row(children: [
              a == null ? IconSquare(Icons.person_search_rounded, size: 42) : NameCircle(a.name, size: 42),
              SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: TextStyle(color: mutedOf(context), fontSize: 12.5, fontWeight: FontWeight.w500)),
                  Text(a?.name ?? tr('اختر الحساب'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  if (b != null && b != 0)
                    Text('${balanceWords(b)} ${money(b.abs())} ${curName(_cur)}', style: TextStyle(fontSize: 12.5, color: b > 0 ? kGreen : kRed, fontWeight: FontWeight.w600)),
                ]),
              ),
              Icon(Icons.unfold_more_rounded, color: mutedOf(context)),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = Ledger.I;
    final v = calc(_amount.text);
    final ok = _from != null && _to != null && v != null && v > 0;
    return Scaffold(
      appBar: AppBar(title: Text(tr('تحويل بين حسابين'))),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 30), children: [
        Text(tr('ينقل المبلغ من حساب إلى آخر: يُخصم من الأول ويُضاف دَينًا على الثاني، كأن الأول دفعه عنك للثاني.'),
            style: TextStyle(color: mutedOf(context), height: 1.6, fontSize: 13.5)),
        SizedBox(height: 12),
        _side(tr('من'), _from, () async {
          final a = await pickAccount(context, except: _to?.id, title: tr('التحويل من'));
          if (a != null) setState(() => _from = a);
        }),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: GlassCircle(Icons.swap_vert_rounded, onTap: () => setState(() {
                  final t = _from;
                  _from = _to;
                  _to = t;
                })),
          ),
        ),
        _side(tr('إلى'), _to, () async {
          final a = await pickAccount(context, except: _from?.id, title: tr('التحويل إلى'));
          if (a != null) setState(() => _to = a);
        }),
        SizedBox(height: 14),
        TextField(
          controller: _amount,
          textAlign: TextAlign.center,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: toneOf(context)),
          decoration: InputDecoration(hintText: tr('المبلغ')),
        ),
        SizedBox(height: 12),
        Pills<String>(values: l.currencies, selected: _cur, label: curName, onChanged: (c) => setState(() => _cur = c)),
        SizedBox(height: 12),
        TextField(controller: _note, decoration: InputDecoration(hintText: tr('التفاصيل (اختياري)'), prefixIcon: Icon(Icons.notes_rounded))),
        SizedBox(height: 12),
        Material(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          child: ListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            leading: Icon(Icons.calendar_month_rounded, color: toneOf(context)),
            title: Text(dateText(_date), style: const TextStyle(fontWeight: FontWeight.w600)),
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime(2100));
              if (d != null) setState(() => _date = DateTime(d.year, d.month, d.day, DateTime.now().hour, DateTime.now().minute));
            },
          ),
        ),
        SizedBox(height: 22),
        SoftButton(
          label: tr('حوّل'),
          icon: Icons.swap_horiz_rounded,
          onTap: ok
              ? () {
                  l.transfer(from: _from!.id, to: _to!.id, amount: (v * 100).roundToDouble() / 100, cur: _cur, note: _note.text, date: _date.millisecondsSinceEpoch);
                  toast(context, tr('تم التحويل من {0} إلى {1}', [_from!.name, _to!.name]));
                  Navigator.pop(context);
                }
              : null,
        ),
      ]),
    );
  }
}


/// «عباراتي»: the ready words for the details of a line. He adds his own, changes them, puts
/// them in his order by holding the three lines, and hides words that came from past lines.
Future<void> editMyNotes(BuildContext context, String? acc) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _MyNotesSheet(acc),
    );

class _MyNotesSheet extends StatefulWidget {
  final String? acc;
  const _MyNotesSheet(this.acc);
  @override
  State<_MyNotesSheet> createState() => _MyNotesSheetState();
}

class _MyNotesSheetState extends State<_MyNotesSheet> {
  final _add = TextEditingController();
  Ledger get l => Ledger.I;

  @override
  void dispose() {
    _add.dispose();
    super.dispose();
  }

  void _keep() {
    l.savePrefs();
    setState(() {});
  }

  void _put() {
    final t = _add.text.trim();
    if (t.isEmpty) return;
    if (!l.myNotes.contains(t)) l.myNotes.add(t);
    l.hiddenNotes.remove(t);
    _add.clear();
    _keep();
  }

  Future<void> _change(int i) async {
    final t = await askText(context, tr('تعديل العبارة'), initial: l.myNotes[i]);
    if (t == null || t.trim().isEmpty) return;
    l.myNotes[i] = t.trim();
    _keep();
  }

  @override
  Widget build(BuildContext context) {
    final muted = mutedOf(context);
    final past = l.recentNotes(widget.acc, max: 14).where((n) => !l.myNotes.contains(n)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.78,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
          Text(tr('عباراتي'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(tr('كلمات جاهزة تضغطها فتُكتب في التفاصيل. رتّبها بسحب الخطوط الثلاثة.'), textAlign: TextAlign.center, style: TextStyle(color: muted, height: 1.6, fontWeight: FontWeight.w500, fontSize: 13)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _add,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _put(),
                decoration: InputDecoration(hintText: tr('مثل: رصيد هاتف'), prefixIcon: const Icon(CupertinoIcons.text_badge_plus)),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(width: 96, child: SoftButton(label: tr('أضف'), height: 50, onTap: _put)),
          ]),
          const SizedBox(height: 10),
          if (l.myNotes.isNotEmpty)
            GroupCard(children: [
              ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                onReorder: (a, b) {
                  if (b > a) b--;
                  final x = l.myNotes.removeAt(a);
                  l.myNotes.insert(b, x);
                  _keep();
                },
                children: [
                  for (final (i, n) in l.myNotes.indexed)
                    ListTile(
                      key: ValueKey('mn$n'),
                      leading: ReorderableDragStartListener(index: i, child: Icon(CupertinoIcons.line_horizontal_3, color: toneOf(context))),
                      title: Text(n, style: const TextStyle(fontWeight: FontWeight.w600)),
                      onTap: () => _change(i),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(icon: Icon(CupertinoIcons.pencil, size: 19, color: toneOf(context)), onPressed: () => _change(i)),
                        IconButton(
                          icon: const Icon(CupertinoIcons.delete, size: 19, color: kRed),
                          onPressed: () {
                            l.myNotes.removeAt(i);
                            _keep();
                          },
                        ),
                      ]),
                    ),
                ],
              ),
            ]),
          if (past.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 14, 6, 6),
              child: Text(tr('من قيودك السابقة'), style: TextStyle(color: muted, fontWeight: FontWeight.w700)),
            ),
            GroupCard(children: [
              for (final n in past)
                ListTile(
                  title: Text(n, style: TextStyle(fontWeight: FontWeight.w600, color: l.hiddenNotes.contains(n) ? muted : null, decoration: l.hiddenNotes.contains(n) ? TextDecoration.lineThrough : null)),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: tr('أضفها إلى عباراتي'),
                      icon: Icon(CupertinoIcons.plus_circle, size: 20, color: toneOf(context)),
                      onPressed: () {
                        l.myNotes.add(n);
                        l.hiddenNotes.remove(n);
                        _keep();
                      },
                    ),
                    IconButton(
                      tooltip: l.hiddenNotes.contains(n) ? tr('أظهرها') : tr('أخفها'),
                      icon: Icon(l.hiddenNotes.contains(n) ? CupertinoIcons.eye : CupertinoIcons.eye_slash, size: 20, color: muted),
                      onPressed: () {
                        if (!l.hiddenNotes.remove(n)) l.hiddenNotes.add(n);
                        _keep();
                      },
                    ),
                  ]),
                ),
            ]),
          ],
        ]),
      ),
    );
  }
}
