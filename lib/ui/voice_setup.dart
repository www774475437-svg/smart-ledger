import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../data/ledger.dart';
import '../services/whisper.dart';
import '../l10n/tr.dart';
import 'kit.dart';

/// The first time he presses the microphone: download the strong recognition, use the phone's
/// own, or write by hand. Returns true when a choice that uses the voice was made.
Future<bool> askVoiceMode(BuildContext c) async {
  final v = await showModalBottomSheet<String>(
    context: c,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(18, 10, 18, 22),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: Container(width: 40, height: 5, decoration: BoxDecoration(color: mutedOf(ctx).withValues(alpha: 0.4), borderRadius: BorderRadius.circular(3)))),
        SizedBox(height: 14),
        Text(tr('التعرّف على صوتك'), textAlign: TextAlign.center, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        SizedBox(height: 6),
        Text(tr('اختر كيف يكتب الدفتر ما تقوله. يمكنك تغيير هذا من الإعدادات في أي وقت.'),
            textAlign: TextAlign.center, style: TextStyle(color: mutedOf(ctx), height: 1.6, fontSize: 13.5)),
        SizedBox(height: 14),
        GroupCard(padding: EdgeInsets.zero, children: [
          GroupTile(
            icon: CupertinoIcons.waveform,
            color: kGoldDeep,
            title: tr('التعرّف القوي ({0} ميغا)', [Whisper.sizeMb['small']]),
            subtitle: tr('يُنزَّل مرة واحدة، ويفهم اللهجات، ويعمل بلا إنترنت'),
            onTap: () => Navigator.pop(ctx, 'small'),
          ),
          GroupTile(
            icon: CupertinoIcons.waveform_path,
            title: tr('النسخة الخفيفة ({0} ميغا)', [Whisper.sizeMb['base']]),
            subtitle: tr('أصغر وأسرع على الجوالات القديمة، وأضعف قليلًا'),
            onTap: () => Navigator.pop(ctx, 'base'),
          ),
          GroupTile(
            icon: CupertinoIcons.mic,
            title: tr('صوت الجوال يكفي'),
            subtitle: tr('سريع ولا يحتاج تنزيلًا، ويحتاج إنترنت في بعض الجوالات'),
            onTap: () => Navigator.pop(ctx, 'system'),
          ),
          GroupTile(
            icon: CupertinoIcons.keyboard,
            title: tr('سأكتب بيدي'),
            subtitle: tr('والدفتر يفهم ما تكتبه كما يفهم الكلام'),
            onTap: () => Navigator.pop(ctx, 'type'),
          ),
        ]),
      ]),
    ),
  );
  if (v == null || !c.mounted) return false;
  final l = Ledger.I;
  if (v == 'type') {
    l.voiceMode = 'system';
    l.savePrefs();
    return false;
  }
  if (v == 'system') {
    l.voiceMode = 'system';
    l.savePrefs();
    return true;
  }
  final ok = await downloadWhisper(c, v);
  if (ok) {
    l.voiceMode = 'whisper';
    l.savePrefs();
  }
  return ok;
}

/// Downloads a speech model with a progress window he can cancel.
Future<bool> downloadWhisper(BuildContext c, String kind) async {
  final progress = ValueNotifier<double>(0);
  var failed = false;
  var open = true;
  final job = Whisper.I.download(kind, (p) => progress.value = p).catchError((_) => failed = true);
  final result = showDialog<void>(
    context: c,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: Text(tr('تنزيل التعرّف على الصوت'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      content: ValueListenableBuilder<double>(
        valueListenable: progress,
        builder: (_, p, __) => Column(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: p, minHeight: 8, color: kGoldDeep)),
          SizedBox(height: 10),
          Text(tr('{0}% من {1} ميغا\nيُفضَّل أن تكون على الواي فاي', [(p * 100).round(), Whisper.sizeMb[kind]]), textAlign: TextAlign.center, style: const TextStyle(height: 1.6)),
        ]),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Whisper.I.cancel();
            open = false;
            Navigator.pop(ctx);
          },
          child: Text(tr('إلغاء')),
        ),
      ],
    ),
  );
  await job;
  if (open && c.mounted) {
    open = false;
    Navigator.of(c, rootNavigator: true).pop();
  }
  await result;
  final ok = !failed && await Whisper.I.installed(kind);
  if (c.mounted) toast(c, ok ? tr('تمّ التنزيل، اضغط الميكروفون وتكلّم') : tr('لم يكتمل التنزيل، حاول مرة أخرى'), bad: !ok);
  return ok;
}
