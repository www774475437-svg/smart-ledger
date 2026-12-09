import SwiftUI
import WatchConnectivity
import WatchKit

let lGold = Color(red: 0.86, green: 0.72, blue: 0.40)
let lGreen = Color(red: 0.30, green: 0.75, blue: 0.45)
let lRed = Color(red: 0.92, green: 0.38, blue: 0.36)

struct Acc: Identifiable, Hashable {
  let n: String
  let b: String
  let s: Int
  var id: String { n }
}

/// The phone sends the accounts (name, balance) and the words of the app in its language;
/// the watch sends back each line he says or writes, and shows what the phone answers.
final class Link: NSObject, ObservableObject, WCSessionDelegate {
  static let I = Link()
  @Published var accs: [Acc] = []
  @Published var curs: [String] = ["دولار"]
  @Published var cur = "دولار"
  @Published var words: [String: String] = [:]
  @Published var answer = ""
  @Published var busy = false

  override init() {
    super.init()
    load(UserDefaults.standard.dictionary(forKey: "ctx") ?? [:])
    if WCSession.isSupported() {
      WCSession.default.delegate = self
      WCSession.default.activate()
    }
  }

  func w(_ k: String, _ ar: String) -> String { words[k] ?? ar }

  func load(_ c: [String: Any]) {
    if let s = c["accs"] as? String, let d = s.data(using: .utf8), let l = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] {
      accs = l.map { Acc(n: $0["n"] as? String ?? "", b: $0["b"] as? String ?? "", s: ($0["s"] as? NSNumber)?.intValue ?? 0) }
    }
    if let s = c["curs"] as? String, let d = s.data(using: .utf8), let l = try? JSONSerialization.jsonObject(with: d) as? [String], !l.isEmpty { curs = l }
    if let s = c["cur"] as? String { cur = s }
    if let s = c["words"] as? String, let d = s.data(using: .utf8), let m = try? JSONSerialization.jsonObject(with: d) as? [String: String] { words = m }
  }

  func session(_ s: WCSession, activationDidCompleteWith st: WCSessionActivationState, error: Error?) {
    let c = s.receivedApplicationContext
    if !c.isEmpty { DispatchQueue.main.async { self.take(c) } }
  }

  func session(_ s: WCSession, didReceiveApplicationContext c: [String: Any]) {
    DispatchQueue.main.async { self.take(c) }
  }

  func take(_ c: [String: Any]) {
    load(c)
    UserDefaults.standard.set(c, forKey: "ctx")
  }

  /// Sends one line; when the phone cannot be reached now, it is queued and written when the ledger opens.
  func send(_ m: [String: Any], done: @escaping () -> Void) {
    busy = true
    answer = w("sending", "يُرسل إلى الجوال…")
    let queue = {
      WCSession.default.transferUserInfo(m)
      DispatchQueue.main.async {
        self.busy = false
        self.answer = self.w("queued", "أُرسل، ويُسجَّل حين يُفتح الدفتر في الجوال")
        WKInterfaceDevice.current().play(.success)
        done()
      }
    }
    guard WCSession.default.activationState == .activated, WCSession.default.isReachable else { queue(); return }
    WCSession.default.sendMessage(m, replyHandler: { r in
      DispatchQueue.main.async {
        self.busy = false
        let a = r["a"] as? String ?? ""
        let ok = (r["ok"] as? Bool) ?? false
        self.answer = (a.isEmpty || a == "queued") ? self.w("queued", "أُرسل، ويُسجَّل حين يُفتح الدفتر في الجوال") : a
        WKInterfaceDevice.current().play(ok ? .success : .failure)
        if ok { done() }
      }
    }, errorHandler: { _ in queue() })
  }
}

@main
struct LedgerWatchApp: App {
  var body: some Scene {
    WindowGroup { NavigationStack { Home() } }
  }
}

struct Home: View {
  @ObservedObject var k = Link.I
  var body: some View {
    List {
      NavigationLink { Speak() } label: {
        HStack(spacing: 8) {
          Image(systemName: "lightbulb.fill").foregroundColor(lGold).font(.title3)
          Text(k.w("speak", "اكتب كما تتكلم")).font(.headline)
        }
        .padding(.vertical, 6)
      }
      .listRowBackground(RoundedRectangle(cornerRadius: 14).fill(lGold.opacity(0.22)))
      if !k.answer.isEmpty {
        Text(k.answer).font(.footnote).foregroundColor(.secondary)
      }
      Section(k.w("accounts", "الحسابات")) {
        if k.accs.isEmpty {
          Text(k.w("empty", "افتح الدفتر في الجوال لتظهر حساباتك هنا")).font(.footnote).foregroundColor(.secondary)
        }
        ForEach(k.accs) { a in
          NavigationLink { Line(acc: a.n) } label: {
            VStack(alignment: .leading, spacing: 2) {
              Text(a.n).font(.body).lineLimit(1)
              Text(a.b).font(.caption2).foregroundColor(a.s > 0 ? lGreen : (a.s < 0 ? lRed : .secondary)).lineLimit(1)
            }
          }
        }
      }
    }
    .navigationTitle(k.w("title", "دفتر الحسابات"))
    .environment(\.layoutDirection, .rightToLeft)
  }
}

/// The lightbulb: he says or writes the whole line, then picks whose it is.
struct Speak: View {
  @ObservedObject var k = Link.I
  @Environment(\.dismiss) var dismiss
  @State var text = ""
  @State var q = ""

  var sorted: [Acc] {
    let t = text
    return k.accs.sorted { (t.contains($0.n) ? 0 : 1) < (t.contains($1.n) ? 0 : 1) }
  }

  var body: some View {
    List {
      TextField(k.w("hint", "مثال: عند ناصر 50 دولار حق الباقة"), text: $text, axis: .vertical)
        .lineLimit(1...4)
      if !text.trimmingCharacters(in: .whitespaces).isEmpty {
        Section(k.w("pick", "لمن هذا القيد؟")) {
          Button { go("") } label: {
            Label(k.w("asSaid", "كما في الجملة"), systemImage: "text.quote").foregroundColor(lGold)
          }
          .disabled(k.busy)
          ForEach(sorted) { a in
            Button { go(a.n) } label: { Text(a.n).lineLimit(1) }.disabled(k.busy)
          }
        }
      }
      if !k.answer.isEmpty { Text(k.answer).font(.footnote).foregroundColor(.secondary) }
    }
    .navigationTitle(k.w("speak", "اكتب كما تتكلم"))
    .environment(\.layoutDirection, .rightToLeft)
  }

  func go(_ name: String) {
    k.send(["t": text, "a": name]) { dismiss() }
  }
}

/// One account: owed to him or he owes, the amount and a note (said or written).
struct Line: View {
  let acc: String
  @ObservedObject var k = Link.I
  @Environment(\.dismiss) var dismiss
  @State var dir = 1
  @State var amount = ""
  @State var note = ""
  @State var cur = ""

  var value: Double? {
    let ar: [Character: Character] = ["٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4", "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9", "٫": ".", ",": "."]
    return Double(String(amount.map { ar[$0] ?? $0 }).trimmingCharacters(in: .whitespaces))
  }

  var body: some View {
    List {
      Picker("", selection: $dir) {
        Text(k.w("toMe", "عنده لي")).tag(1)
        Text(k.w("iOwe", "عندي له")).tag(-1)
      }
      .pickerStyle(.navigationLink)
      .foregroundColor(dir > 0 ? lGreen : lRed)
      TextField(k.w("amount", "المبلغ"), text: $amount)
      if k.curs.count > 1 {
        Picker("", selection: $cur) {
          ForEach(k.curs, id: \.self) { Text($0).tag($0) }
        }
        .pickerStyle(.navigationLink)
      }
      TextField(k.w("note", "ملاحظة"), text: $note, axis: .vertical).lineLimit(1...3)
      Button {
        guard let v = value, v > 0 else { WKInterfaceDevice.current().play(.failure); return }
        k.send(["a": acc, "m": v, "d": dir, "c": cur, "n": note]) { dismiss() }
      } label: {
        Text(k.w("save", "سجّل")).frame(maxWidth: .infinity).font(.headline)
      }
      .tint(lGold)
      .disabled(k.busy || (value ?? 0) <= 0)
      if !k.answer.isEmpty { Text(k.answer).font(.footnote).foregroundColor(.secondary) }
    }
    .navigationTitle(acc)
    .environment(\.layoutDirection, .rightToLeft)
    .onAppear { if cur.isEmpty { cur = k.cur } }
  }
}
