import SwiftUI
import WidgetKit
import Security

// The figures the app leaves in the keychain group it shares with these widgets, already in his
// language: what he is owed and owes, his boxes, the coming dues and the biggest debts.
func ledgerData() -> [String: String] {
  var q: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "ledger_widgets",
    kSecAttrAccount as String: "data",
    kSecReturnData as String: true,
    kSecMatchLimit as String: kSecMatchLimitOne,
  ]
  if let g = Bundle.main.object(forInfoDictionaryKey: "LedgerShareGroup") as? String, !g.isEmpty, !g.hasPrefix("$") {
    q[kSecAttrAccessGroup as String] = g
  }
  var out: AnyObject?
  guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data,
        let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: String] else { return [:] }
  return j
}

let lGreen = Color(red: 0.20, green: 0.78, blue: 0.35)
let lRed = Color(red: 1.0, green: 0.23, blue: 0.19)
let lGold = Color(red: 0.94, green: 0.81, blue: 0.47)
let lDeep1 = Color(red: 0.12, green: 0.33, blue: 0.27)
let lDeep2 = Color(red: 0.06, green: 0.15, blue: 0.11)

struct LedgerEntry: TimelineEntry {
  let date: Date
  let d: [String: String]
  func s(_ k: String, _ def: String = "") -> String { d[k] ?? def }
  var rtl: Bool { s("rtl", "1") == "1" }
  var empty: Bool { d.isEmpty }
}

struct LedgerProvider: TimelineProvider {
  func placeholder(in context: Context) -> LedgerEntry { LedgerEntry(date: Date(), d: sample) }
  func getSnapshot(in context: Context, completion: @escaping (LedgerEntry) -> Void) {
    let d = ledgerData()
    completion(LedgerEntry(date: Date(), d: d.isEmpty ? sample : d))
  }
  func getTimeline(in context: Context, completion: @escaping (Timeline<LedgerEntry>) -> Void) {
    let e = LedgerEntry(date: Date(), d: ledgerData())
    // the app asks for a fresh drawing whenever the book changes; this is only a fallback
    completion(Timeline(entries: [e], policy: .after(Date().addingTimeInterval(3600))))
  }
}

let sample: [String: String] = [
  "rtl": "1", "cur": "دولار", "me": "1,750", "iowe": "35", "net": "1,715", "netpos": "1",
  "l_app": "دفتر الحسابات", "l_me": "عنده لي", "l_iowe": "عندي له", "l_net": "الصافي لك",
  "l_box": "مجموع خزائنك", "l_spent": "صرف الشهر", "l_in": "دخل الشهر", "box": "2,000", "spent": "1,790", "in": "3,790",
  "l_due": "المستحقات القادمة", "l_top": "أكبر المبالغ التي لك", "l_none": "لا شيء الآن",
  "due_n": "2", "due0_name": "محمد", "due0_amt": "200 دولار", "due0_when": "اليوم", "due0_late": "0",
  "due1_name": "أبو جمعة", "due1_amt": "10 دولار", "due1_when": "غدًا", "due1_late": "0",
  "top_n": "2", "top0_name": "محمد", "top0_amt": "1,200", "top1_name": "ناصر", "top1_amt": "550",
]

enum Back { case deep, plain, clear }

extension View {
  @ViewBuilder func ledgerBack(_ b: Back) -> some View {
    if #available(iOSApplicationExtension 17.0, *) {
      switch b {
      case .deep:
        self.containerBackground(for: .widget) { LinearGradient(colors: [lDeep1, lDeep2], startPoint: .topTrailing, endPoint: .bottomLeading) }
      case .plain:
        self.containerBackground(for: .widget) { Color(UIColor.systemBackground) }
      case .clear:
        self.containerBackground(for: .widget) { Color.clear }
      }
    } else {
      switch b {
      case .deep:
        self.padding(14).background(LinearGradient(colors: [lDeep1, lDeep2], startPoint: .topTrailing, endPoint: .bottomLeading))
      case .plain:
        self.padding(14).background(Color(UIColor.systemBackground))
      case .clear:
        self
      }
    }
  }
}

struct Head: View {
  let text: String
  let icon: String
  let tint: Color
  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundColor(tint)
      Text(text).font(.system(size: 13, weight: .semibold)).foregroundColor(tint).lineLimit(1)
      Spacer(minLength: 0)
    }
  }
}

// ---------------- what he is owed and owes ----------------

struct BalanceView: View {
  @Environment(\.widgetFamily) var family
  let e: LedgerEntry
  var body: some View {
    Group {
      switch family {
      case .accessoryInline:
        Text("\(e.s("l_me")) \(e.s("me")) • \(e.s("l_iowe")) \(e.s("iowe"))")
      case .accessoryCircular:
        VStack(spacing: 0) {
          Image(systemName: "arrow.down.left").font(.system(size: 11, weight: .bold))
          Text(e.s("me", "—")).font(.system(size: 13, weight: .bold)).minimumScaleFactor(0.5).lineLimit(1)
        }
      case .accessoryRectangular:
        VStack(alignment: .leading, spacing: 2) {
          Text(e.s("l_app")).font(.system(size: 12, weight: .semibold)).lineLimit(1)
          Text("\(e.s("l_me")) \(e.s("me"))").font(.system(size: 14, weight: .bold)).lineLimit(1)
          Text("\(e.s("l_iowe")) \(e.s("iowe"))").font(.system(size: 13, weight: .medium)).lineLimit(1)
        }
      case .systemMedium:
        VStack(alignment: .leading, spacing: 10) {
          Head(text: e.s("l_app"), icon: "book.closed.fill", tint: lGold)
          HStack(spacing: 10) {
            Tile(label: e.s("l_me"), value: e.s("me", "—"), unit: e.s("cur"), tint: lGreen, icon: "arrow.down.left")
            Tile(label: e.s("l_iowe"), value: e.s("iowe", "—"), unit: e.s("cur"), tint: lRed, icon: "arrow.up.right")
          }
          Text("\(e.s("l_net")) \(e.s("net")) \(e.s("cur"))").font(.system(size: 12, weight: .medium)).foregroundColor(.white.opacity(0.75)).lineLimit(1)
        }
      default:
        VStack(alignment: .leading, spacing: 6) {
          Head(text: e.s("l_app"), icon: "book.closed.fill", tint: lGold)
          Spacer(minLength: 0)
          Text(e.s("l_me")).font(.system(size: 12, weight: .medium)).foregroundColor(.white.opacity(0.75))
          Text(e.s("me", "—")).font(.system(size: 26, weight: .bold)).foregroundColor(lGreen).minimumScaleFactor(0.5).lineLimit(1)
          Text("\(e.s("l_iowe")) \(e.s("iowe"))").font(.system(size: 13, weight: .semibold)).foregroundColor(Color(red: 1, green: 0.55, blue: 0.5)).lineLimit(1)
          Text(e.s("cur")).font(.system(size: 11, weight: .medium)).foregroundColor(.white.opacity(0.6))
        }
      }
    }
    .environment(\.layoutDirection, e.rtl ? .rightToLeft : .leftToRight)
    .ledgerBack(family == .systemSmall || family == .systemMedium ? .deep : .clear)
  }
}

struct Tile: View {
  let label: String
  let value: String
  let unit: String
  let tint: Color
  let icon: String
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 4) {
        Image(systemName: icon).font(.system(size: 11, weight: .bold)).foregroundColor(tint)
        Text(label).font(.system(size: 12, weight: .medium)).foregroundColor(.white.opacity(0.8)).lineLimit(1)
      }
      Text(value).font(.system(size: 22, weight: .bold)).foregroundColor(.white).minimumScaleFactor(0.5).lineLimit(1)
      Text(unit).font(.system(size: 11)).foregroundColor(.white.opacity(0.6)).lineLimit(1)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(10)
    .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.12)))
  }
}

struct BalanceWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "LedgerBalance", provider: LedgerProvider()) { e in BalanceView(e: e) }
      .configurationDisplayName("ما لك وما عليك")
      .description("ما عند الناس لك، وما عندك لهم.")
      .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline, .accessoryCircular])
  }
}

// ---------------- his boxes ----------------

struct BoxView: View {
  @Environment(\.widgetFamily) var family
  let e: LedgerEntry
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Head(text: e.s("l_box"), icon: "tray.full.fill", tint: lGold)
      Spacer(minLength: 0)
      HStack(alignment: .firstTextBaseline, spacing: 4) {
        Text(e.s("box", "—")).font(.system(size: family == .systemSmall ? 26 : 32, weight: .bold)).foregroundColor(.white).minimumScaleFactor(0.5).lineLimit(1)
        Text(e.s("cur")).font(.system(size: 12, weight: .semibold)).foregroundColor(lGold)
      }
      if family == .systemSmall {
        Text("\(e.s("l_spent")) \(e.s("spent"))").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(red: 1, green: 0.55, blue: 0.5)).lineLimit(1)
        Text("\(e.s("l_in")) \(e.s("in"))").font(.system(size: 12, weight: .semibold)).foregroundColor(lGreen).lineLimit(1)
      } else {
        HStack(spacing: 10) {
          Tile(label: e.s("l_spent"), value: e.s("spent", "0"), unit: e.s("cur"), tint: lRed, icon: "arrow.up.right")
          Tile(label: e.s("l_in"), value: e.s("in", "0"), unit: e.s("cur"), tint: lGreen, icon: "arrow.down.left")
        }
      }
    }
    .environment(\.layoutDirection, e.rtl ? .rightToLeft : .leftToRight)
    .ledgerBack(.deep)
  }
}

struct BoxWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "LedgerBox", provider: LedgerProvider()) { e in BoxView(e: e) }
      .configurationDisplayName("الصندوق")
      .description("مجموع خزائنك، وصرف الشهر ودخله.")
      .supportedFamilies([.systemSmall, .systemMedium])
  }
}

// ---------------- lists: the coming dues, the biggest debts ----------------

struct Row: View {
  let name: String
  let detail: String
  let late: Bool
  var body: some View {
    HStack(spacing: 8) {
      Circle().fill(late ? lRed : lGold).frame(width: 7, height: 7)
      Text(name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
      Spacer(minLength: 4)
      Text(detail).font(.system(size: 12, weight: .semibold)).foregroundColor(late ? lRed : .secondary).lineLimit(1)
    }
  }
}

struct LinesView: View {
  @Environment(\.widgetFamily) var family
  let e: LedgerEntry
  let dues: Bool
  var body: some View {
    let n = Int(e.s(dues ? "due_n" : "top_n", "0")) ?? 0
    let shown = min(n, family == .systemLarge ? 5 : 3)
    VStack(alignment: .leading, spacing: 8) {
      Head(text: e.s(dues ? "l_due" : "l_top"), icon: dues ? "calendar" : "chart.bar.fill", tint: dues ? lRed : lGreen)
      if shown == 0 {
        Spacer(minLength: 0)
        Text(e.s("l_none")).font(.system(size: 14, weight: .medium)).foregroundColor(.secondary).frame(maxWidth: .infinity)
        Spacer(minLength: 0)
      } else {
        ForEach(0..<shown, id: \.self) { i in
          if dues {
            let amt = e.s("due\(i)_amt")
            Row(name: e.s("due\(i)_name"), detail: (amt.isEmpty ? "" : amt + " • ") + e.s("due\(i)_when"), late: e.s("due\(i)_late") == "1")
          } else {
            Row(name: e.s("top\(i)_name"), detail: e.s("top\(i)_amt") + " " + e.s("cur"), late: false)
          }
        }
        Spacer(minLength: 0)
      }
    }
    .environment(\.layoutDirection, e.rtl ? .rightToLeft : .leftToRight)
    .ledgerBack(.plain)
  }
}

struct DuesWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "LedgerDues", provider: LedgerProvider()) { e in LinesView(e: e, dues: true) }
      .configurationDisplayName("المستحقات القادمة")
      .description("مواعيد السداد الأقرب، والمتأخر بالأحمر.")
      .supportedFamilies([.systemMedium, .systemLarge])
  }
}

struct TopWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "LedgerTop", provider: LedgerProvider()) { e in LinesView(e: e, dues: false) }
      .configurationDisplayName("أكبر الديون")
      .description("أكبر المبالغ التي لك عند الناس.")
      .supportedFamilies([.systemMedium, .systemLarge])
  }
}

@main
struct LedgerWidgets: WidgetBundle {
  var body: some Widget {
    BalanceWidget()
    BoxWidget()
    DuesWidget()
    TopWidget()
  }
}
