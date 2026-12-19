import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzd;
import 'package:timezone/timezone.dart' as tz;

import '../data/ledger.dart';
import '../l10n/tr.dart';

/// The reminders and instalments ring on the phone itself on their day, even when the book is
/// closed: the phone keeps them, so no server and no internet are needed. Each change of the book
/// plans them again (the phone keeps at most 60 of the nearest).
class Bells {
  Bells._();
  static final Bells I = Bells._();

  final _n = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  Timer? _t;

  bool get _phone => !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

  Future<bool> _init() async {
    if (_ready) return true;
    if (!_phone) return false;
    try {
      tzd.initializeTimeZones();
      await _n.initialize(settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ));
      _ready = true;
    } catch (_) {}
    return _ready;
  }

  /// Asks the phone once, the first time there is a reminder to ring.
  Future<void> _ask() async {
    final sp = await SharedPreferences.getInstance();
    if (sp.getBool('bells_asked') == true) return;
    await sp.setBool('bells_asked', true);
    try {
      await _n.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, badge: true, sound: true);
      await _n.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    } catch (_) {}
  }

  /// Plans again a moment after the last change (many quick changes cost one planning).
  void soon() {
    if (!_phone) return;
    _t?.cancel();
    _t = Timer(const Duration(seconds: 2), plan);
  }

  Future<void> plan() async {
    if (!await _init()) return;
    final l = Ledger.I;
    final now = DateTime.now();
    final due = <(Reminder, DateTime)>[];
    if (l.bells) {
      for (final r in l.reminders) {
        if (r.done) continue;
        final a = l.account(r.acc);
        if (a == null || a.mute) continue;
        var d = DateTime.fromMillisecondsSinceEpoch(r.date);
        if (d.hour == 0 && d.minute == 0) d = DateTime(d.year, d.month, d.day, 9);
        if (d.isAfter(now)) due.add((r, d));
      }
    }
    due.sort((x, y) => x.$2.compareTo(y.$2));
    try {
      await _n.cancelAll();
      if (due.isEmpty) return;
      await _ask();
      final details = NotificationDetails(
        android: AndroidNotificationDetails('reminders', tr('التذكيرات'), importance: Importance.high, priority: Priority.high),
        iOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true, presentBadge: false),
      );
      var id = 0;
      for (final (r, d) in due.take(60)) {
        final a = l.account(r.acc)!;
        final what = r.amount != null
            ? '${r.note.isEmpty ? tr('القسط') : r.note}: ${money(r.amount!)} ${curName(r.cur ?? l.defaultCur)}'
            : (r.note.isEmpty ? tr('موعد تذكيره اليوم') : r.note);
        await _n.zonedSchedule(
          id: id++,
          title: a.name,
          body: what,
          scheduledDate: tz.TZDateTime.from(d.toUtc(), tz.UTC),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (_) {}
  }
}
