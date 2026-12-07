import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../data/ledger.dart';
import '../services/whisper.dart';
import 'kit.dart';

/// The first time he presses the microphone: download the strong recognition, use the phone's
/// own, or write by hand. Returns true when a choice that uses the voice was made.
Future<bool> askVoiceMode(BuildContext c) async {
  final v = await showModalBottomSheet<String>(
    context: c,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: Container(width: 40, height: 5, decoration: BoxDecoration(color: mutedOf(ctx).withValues(alpha: 0.4), borderRadius: BorderRadius.circular(3)))),
        const SizedBox(height: 14),
        const Text('التعرّف على صوتك', textAlign: TextAlign.center, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('اختر كيف يكتب الدفتر ما تقوله. يمكنك تغيير هذا من الإعدادات في أي وقت.',
            textAlign: TextAlign.center, style: TextStyle(color: mutedOf(ctx), height: 1.6, fontSize: 13.5)),
        const SizedBox(height: 14),
        GroupCard(padding: EdgeInsets.zero, children: [
          GroupTile(
            icon: CupertinoIcons.waveform,
            color: kGoldDeep,
            title: 'التعرّف القوي (${Whisper.sizeMb['small']} ميغا)',
            subtitle: 'يُنزَّل مرة واحدة، ويفهم اللهجات، ويعمل بلا إنترنت',
            onTap: () => Navigator.pop(ctx, 'small'),
          ),
          GroupTile(
            icon: CupertinoIcons.waveform_path,
            title: 'النسخة الخفيفة (${Whisper.sizeMb['base']} ميغا)',
            subtitle: 'أصغر وأسرع على الجوالات القديمة، وأضعف قليلًا',
            onTap: () => Navigator.pop(ctx, 'base'),
          ),
          GroupTile(
            icon: CupertinoIcons.mic,
            title: 'صوت الجوال يكفي',
            subtitle: 'سريع ولا يحتاج تنزيلًا، ويحتاج إنترنت في بعض الجوالات',
            onTap: () => Navigator.pop(ctx, 'system'),
          ),
          GroupTile(
            icon: CupertinoIcons.keyboard,
            title: 'سأكتب بيدي',
            subtitle: 'والدفتر يفهم ما تكتبه كما يفهم الكلام',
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
      title: const Text('تنزيل التعرّف على الصوت', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      content: ValueListenableBuilder<double>(
        valueListenable: progress,
        builder: (_, p, __) => Column(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: p, minHeight: 8, color: kGoldDeep)),
          const SizedBox(height: 10),
          Text('${(p * 100).round()}% من ${Whisper.sizeMb[kind]} ميغا\nيُفضَّل أن تكون على الواي فاي', textAlign: TextAlign.center, style: const TextStyle(height: 1.6)),
        ]),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Whisper.I.cancel();
            open = false;
            Navigator.pop(ctx);
          },
          child: const Text('إلغاء'),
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
  if (c.mounted) toast(c, ok ? 'تمّ التنزيل، اضغط الميكروفون وتكلّم' : 'لم يكتمل التنزيل، حاول مرة أخرى', bad: !ok);
  return ok;
}
