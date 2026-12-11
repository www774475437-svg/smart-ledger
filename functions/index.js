// The server's part of «دفتر الحسابات الذكي». It runs only on the Blaze plan:
//   firebase deploy --only functions --project smart-ledger-2635a
// 1) tells the shop, while its book is closed, that a customer answered a link;
// 2) keeps the day's counts for the developer's panel.
const { onDocumentUpdated } = require('firebase-functions/v2/firestore');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
initializeApp();

const WORDS = {
  ar: { yes: 'أقرّ {n} برصيده', no: 'اعترض {n} على رصيده', pic: '{n} أرسل صورة سداد {a}', paid: 'سدّد {n} {a}', app: 'دفتر الحسابات الذكي' },
  en: { yes: '{n} agreed his balance', no: '{n} objected to his balance', pic: '{n} sent a payment picture of {a}', paid: '{n} paid {a}', app: 'Smart Ledger' },
};

exports.linkAnswered = onDocumentUpdated('links/{id}', async (ev) => {
  const b = ev.data.before.data(), a = ev.data.after.data();
  if (!(b.s === 0 && a.s === 1) || !a.r) return;
  const db = getFirestore();
  const day = new Date().toISOString().slice(0, 10);
  await db.doc('meta/usage').set({ [day]: { answers: FieldValue.increment(1) } }, { merge: true });
  if (a.nb) return; // his bell is off
  const u = (await db.doc('users/' + a.o).get()).data() || {};
  if (!u.fcm || u.bl === false) return;
  const w = WORDS[u.lg === 'ar' || u.lg === 'ur' ? 'ar' : 'en'];
  const r = a.r, n = a.n || '';
  let t;
  if (a.k === 'p') t = (r.paid ? w.paid : w.pic).replace('{a}', r.amt || a.am || '');
  else t = Object.values(r.m || {}).every((v) => v === 'y') ? w.yes : w.no;
  try {
    await getMessaging().send({ token: u.fcm, notification: { title: w.app, body: t.replace('{n}', n) }, apns: { payload: { aps: { sound: 'default' } } } });
    await db.doc('meta/usage').set({ [day]: { pushes: FieldValue.increment(1) } }, { merge: true });
  } catch (e) {
    console.log('push failed', e.code || e);
  }
});
