import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/tr.dart';
import '../services/account.dart';
import 'kit.dart';

/// Before the book opens: he signs in with Google or Apple, then writes his name once and is given
/// his number. When he was in before, the book opens straight away, with or without the internet.
class AccountGate extends StatefulWidget {
  final Widget child;
  const AccountGate({super.key, required this.child});
  @override
  State<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<AccountGate> {
  @override
  void initState() {
    super.initState();
    if (Account.needed) Account.I.init();
  }

  @override
  Widget build(BuildContext context) {
    if (!Account.needed) return widget.child;
    return ListenableBuilder(
      listenable: Account.I,
      builder: (context, _) {
        final a = Account.I;
        if (a.complete) return widget.child;
        if (!a.started) return const _Wait();
        if (!a.signedIn) return const SignInScreen();
        return const _NameScreen();
      },
    );
  }
}

class _Wait extends StatelessWidget {
  const _Wait();
  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator.adaptive()));
}

/// The page with the two ways in.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  String _err = '';

  Future<void> _go(Future<String?> Function() f) async {
    HapticFeedback.selectionClick();
    setState(() => _err = '');
    final e = await f();
    if (mounted && e != null && e.isNotEmpty) setState(() => _err = e);
  }

  @override
  Widget build(BuildContext context) {
    final a = Account.I;
    final muted = mutedOf(context);
    final dark = isDark(context);
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: a,
          builder: (context, _) => Padding(
            padding: const EdgeInsets.fromLTRB(26, 10, 26, 18),
            child: Column(children: [
              const Spacer(flex: 3),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(34),
                  boxShadow: [BoxShadow(color: kGold.withValues(alpha: 0.26), blurRadius: 34, offset: const Offset(0, 12))],
                ),
                child: ClipRRect(borderRadius: BorderRadius.circular(34), child: Image.asset('assets/images/icon.png', width: 128, height: 128)),
              ),
              const SizedBox(height: 26),
              Text(tr('دفتر الحسابات الذكي'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text(tr('سجّل دخولك مرة واحدة ليكون لك حساب في الدفتر برقم خاص بك.'),
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.7, color: muted, fontWeight: FontWeight.w600)),
              const Spacer(flex: 4),
              if (Account.appleOffered) ...[
                _Way(
                  label: tr('المتابعة بحساب أبل'),
                  icon: Icons.apple,
                  dark: !dark,
                  onTap: a.busy ? null : () => _go(a.signInApple),
                ),
                const SizedBox(height: 12),
              ],
              _Way(
                label: tr('المتابعة بحساب جوجل'),
                google: true,
                dark: false,
                onTap: a.busy ? null : () => _go(a.signInGoogle),
              ),
              SizedBox(
                height: 54,
                child: Center(
                  child: a.busy
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                      : Text(_err, textAlign: TextAlign.center, style: const TextStyle(color: kRed, fontWeight: FontWeight.w700, fontSize: 13.5)),
                ),
              ),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(CupertinoIcons.lock_fill, size: 14, color: muted),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(tr('دفترك محفوظ في جوالك وفي حسابك، ولا يراه أحد غيرك.'),
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: muted, fontWeight: FontWeight.w600)),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// One way in: a full-width capsule, black (or white at night) for Apple, white for Google.
class _Way extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool google;
  final bool dark;
  final VoidCallback? onTap;
  const _Way({required this.label, this.icon, this.google = false, required this.dark, this.onTap});

  @override
  Widget build(BuildContext context) {
    final bg = dark ? const Color(0xFF0B0B0C) : Colors.white;
    final ink = dark ? Colors.white : const Color(0xFF1F1F1F);
    return Opacity(
      opacity: onTap == null ? 0.55 : 1,
      child: Pulse(
        child: Material(
          color: bg,
          shape: StadiumBorder(side: BorderSide(color: dark ? Colors.transparent : const Color(0xFFDADCE0))),
          elevation: 0,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: SizedBox(
              height: 54,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (google) const _GoogleG(size: 20) else Icon(icon, color: ink, size: 24),
                const SizedBox(width: 10),
                Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ink)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Google's «G», drawn in its four colours.
class _GoogleG extends StatelessWidget {
  final double size;
  const _GoogleG({required this.size});
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _GPainter());
}

class _GPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width * 0.2;
    final r = Rect.fromLTWH(w / 2, w / 2, s.width - w, s.height - w);
    Paint p(Color col) => Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = w;
    const d = 3.14159265 / 180;
    c.drawArc(r, -40 * d, -95 * d, false, p(const Color(0xFFEA4335)));
    c.drawArc(r, -135 * d, -90 * d, false, p(const Color(0xFFFBBC05)));
    c.drawArc(r, 135 * d, -95 * d, false, p(const Color(0xFF34A853)));
    c.drawArc(r, 40 * d, -40 * d, false, p(const Color(0xFF4285F4)));
    c.drawRect(Rect.fromLTWH(s.width / 2, s.height / 2 - w / 2, s.width / 2 - w / 4, w), Paint()..color = const Color(0xFF4285F4));
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}

/// After the first sign-in: his name, which is all the other side of a shared account will see with his number.
class _NameScreen extends StatefulWidget {
  const _NameScreen();
  @override
  State<_NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends State<_NameScreen> {
  late final TextEditingController _t = TextEditingController(text: Account.I.user?.displayName ?? '');
  String _err = '';

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _err = '');
    final e = await Account.I.register(_t.text);
    if (mounted && e != null) setState(() => _err = e);
  }

  @override
  Widget build(BuildContext context) {
    final a = Account.I;
    final muted = mutedOf(context);
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: a,
          builder: (context, _) => ListView(padding: const EdgeInsets.fromLTRB(24, 30, 24, 24), children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(onPressed: a.busy ? null : a.signOut, child: Text(tr('حساب آخر'))),
            ),
            const SizedBox(height: 20),
            Center(
              child: Container(
                width: 86,
                height: 86,
                decoration: BoxDecoration(shape: BoxShape.circle, color: kGold.withValues(alpha: 0.15)),
                child: Icon(CupertinoIcons.person_fill, size: 42, color: toneOf(context)),
              ),
            ),
            const SizedBox(height: 20),
            Text(tr('ما اسمك؟'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(tr('يظهر اسمك ورقمك فقط لمن تربط حسابك معه، ولا يستطيع أحد البحث عنك.'),
                textAlign: TextAlign.center, style: TextStyle(fontSize: 14.5, height: 1.7, color: muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 26),
            TextField(
              controller: _t,
              autofocus: true,
              maxLength: 40,
              textAlign: TextAlign.center,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
              decoration: InputDecoration(hintText: tr('اسمك'), counterText: ''),
            ),
            SizedBox(
              height: 44,
              child: Center(child: Text(_err, textAlign: TextAlign.center, style: const TextStyle(color: kRed, fontWeight: FontWeight.w700))),
            ),
            SoftButton(label: a.busy ? tr('لحظة…') : tr('متابعة'), onTap: a.busy ? null : _save),
            const SizedBox(height: 14),
            Text(a.email, textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12.5)),
          ]),
        ),
      ),
    );
  }
}

/// The account's card in the settings: name, number, change of name, sign out, and for the developer the count.
class AccountCard extends StatelessWidget {
  const AccountCard({super.key});
  @override
  Widget build(BuildContext context) {
    if (!Account.needed) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Account.I,
      builder: (context, _) {
        final a = Account.I;
        if (!a.complete) return const SizedBox.shrink();
        return GroupCard(title: tr('حسابك'), children: [
          GroupTile(
            icon: CupertinoIcons.person_crop_circle_fill,
            color: kGoldDeep,
            title: a.name,
            subtitle: tr('رقمك: {0}', [a.number]),
            onTap: () async {
              final v = await askText(context, tr('اسمك'), initial: a.name);
              if (v == null || !context.mounted) return;
              final e = await a.rename(v);
              if (context.mounted) toast(context, e ?? tr('حُفظ'), bad: e != null);
            },
          ),
          GroupTile(
            icon: CupertinoIcons.square_arrow_right,
            color: kRed,
            title: tr('تسجيل الخروج'),
            subtitle: a.email,
            onTap: () async {
              if (await confirm(context, tr('تسجيل الخروج'), tr('تبقى قيودك في جوالك، وتدخل بعدها بحسابك من جديد.'), yes: tr('خروج'), danger: true)) {
                await a.signOut();
              }
            },
          ),
          GroupTile(
            icon: CupertinoIcons.delete_solid,
            color: kRed,
            titleColor: kRed,
            title: tr('حذف حسابي نهائيًا'),
            subtitle: tr('يُحذف حسابك ودفترك المحفوظ من خوادمنا، ولا يمكن التراجع'),
            onTap: () async {
              if (!await confirm(context, tr('حذف حسابي نهائيًا'),
                  tr('سيُحذف حسابك واسمك ورقمك {0} ودفترك المحفوظ في حسابك من خوادمنا نهائيًا، ولا يمكن استرجاعه. وتبقى قيود هذا الجوال فيه حتى تمسحها من الإعدادات.', [a.number]),
                  yes: tr('احذف نهائيًا'), danger: true)) {
                return;
              }
              final e = await a.deleteForever();
              if (context.mounted && e != null && e.isNotEmpty) toast(context, e, bad: true);
            },
          ),
        ]);
      },
    );
  }
}
