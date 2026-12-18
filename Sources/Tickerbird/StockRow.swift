import SwiftUI

struct InsertLine: View {
    let horizontal: Bool
    var body: some View {
        Group {
            if horizontal {
                HStack(spacing: 0) {
                    Circle().stroke(Color.accentColor, lineWidth: 2).frame(width: 7, height: 7)
                    Rectangle().fill(Color.accentColor).frame(height: 2)
                }
            } else {
                VStack(spacing: 0) {
                    Circle().stroke(Color.accentColor, lineWidth: 2).frame(width: 7, height: 7)
                    Rectangle().fill(Color.accentColor).frame(width: 2)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Buttons shown when hovering a row; each can be turned off in Settings
enum RowButton: String, CaseIterable {
    case fav, pin, bar, alert, eye, add
    static let key = "hiddenRowButtons"   // turned-off buttons, comma-separated
    static let defaultHidden = "add,alert,eye,pin"   // like Apple: few buttons, the rest in the context menu
    var label: String {
        switch self {
        case .fav: t("Favorites")
        case .pin: t("Pin")
        case .bar: t("Show in menu bar")
        case .alert: t("Price alert")
        case .eye: t("Hide from portfolio")
        case .add: t("Add to portfolio")
        }
    }
    var on: Bool { !(UserDefaults.standard.string(forKey: Self.key) ?? Self.defaultHidden).split(separator: ",").contains(Substring(rawValue)) }
}

struct IconButton: View {
    let system: String
    var tint: Color = .secondary
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: system).font(.callout.weight(.medium))
                .frame(width: 24, height: 24)
                .background(Color(nsColor: .secondarySystemFill), in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain).foregroundStyle(tint)
        .help(help)
    }
}

// MARK: Zeile

struct StockRow: View {
    @EnvironmentObject var store: Store
    let item: Item
    let quote: Quote?
    let showHolding: Bool
    var hoverActions: AnyView? = nil
    /// 0 Tag %, 1 Tag absolut, 2 seit Kauf %, 3 seit Kauf absolut (gilt für alle Zeilen)
    @AppStorage("rowMetric") private var metric = 0
    @AppStorage("hideTotal") private var hideTotal = false
    /// Depotwert ausgeblendet: auch Stückzahl, Positionswert und Gewinn verbergen
    private var masked: Bool { showHolding && hideTotal }

    /// Text, Vorzeichenwert (für die Farbe) und Bezeichnung der gewählten Kennzahl
    private func badge(_ q: Quote) -> (text: String, value: Double?, label: String) {
        let pos = showHolding ? store.position(item) : nil
        let shares = pos?.shares ?? 0
        let cur = store.displayCurrency
        func money(_ v: Double) -> String {
            store.toDisplay(v, q.currency).map { Fmt.price($0, cur, signed: true) } ?? Fmt.price(v, q.currency, signed: true)
        }
        switch showHolding ? metric : metric % 2 {
        case 1:
            let v = showHolding ? q.change * shares : q.change
            return (money(v), v, "Today")
        case 2, 3:
            guard let buy = pos?.buyPrice, buy > 0 else { return ("–", nil, "Since purchase") }
            let v = (q.price - buy) * shares
            return (metric == 2 ? Fmt.percent((q.price / buy - 1) * 100) : money(v), v, "Since purchase")
        default:
            return (Fmt.percent(q.changePercent), q.change, "Today")
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    if item.pinned {
                        Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(.primary)
                    }
                    Text(item.name).font(.body.weight(.medium)).lineLimit(1)
                    if store.alerts.contains(where: { $0.symbol == item.symbol && $0.active }) {
                        Image(systemName: "bell.fill").font(.system(size: 8)).foregroundStyle(.primary)
                    }
                }
                Text((showHolding ? "\(masked ? "••••" : Fmt.shares(store.position(item)?.shares ?? 0)) \(t("sh.")) · \(item.symbol)" : item.symbol)
                     + (quote?.estimated == true ? " · ≈ " + t("estimated") : ""))
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    .help(quote?.estimated == true ? t("Price entered by you, no live quote.") : "")
            }
            Spacer(minLength: 4)
            if let hoverActions {
                hoverActions
            } else if let q = quote, q.closes.count > 2 {
                Sparkline(values: q.closes, baseline: q.previousClose)
                    .stroke(Color.trend(q.change), lineWidth: 1.2)
                    .frame(width: 54, height: 22)
            }
            VStack(alignment: .trailing, spacing: 3) {
                if let q = quote {
                    let raw = showHolding ? q.price * (store.position(item)?.shares ?? 0) : q.price
                    let converted = store.toDisplay(raw, q.currency)
                    Text(masked ? "••••••" : converted.map { Fmt.price($0, store.displayCurrency) } ?? Fmt.price(raw, q.currency))
                        .font(.body.weight(.semibold)).monospacedDigit()
                    let m = badge(q)
                    Button {
                        metric = (metric + 1) % (showHolding ? 4 : 2)
                    } label: {
                        Text(masked && metric > 0 ? "••••" : m.text)
                            .font(.subheadline.weight(.semibold)).monospacedDigit()
                            .foregroundStyle(.white)
                            .frame(minWidth: 62, alignment: .trailing)
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(m.value.map(Color.trend) ?? Color.gray, in: RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                    .help(t(m.label) + " – " + t("Click to switch the value"))
                } else if store.noQuote.contains(item.symbol) {
                    Text(t("No quote"))
                        .font(.subheadline).foregroundStyle(.secondary)
                        .help(t("Your data source has no quote for this listing."))
                    Button(t("Enter price")) { store.manualEdit = item.symbol }
                        .buttonStyle(.link).font(.subheadline)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
        }
        .popover(isPresented: Binding(get: { store.manualEdit == item.symbol },
                                      set: { if !$0 && store.manualEdit == item.symbol { store.manualEdit = nil } }),
                 arrowEdge: .trailing) {
            ManualQuoteEditor(item: item).environmentObject(store)
        }
    }
}

/// Kurs selbst eintragen, optional mit Referenz fortschreiben
struct ManualQuoteEditor: View {
    @EnvironmentObject var store: Store
    let item: Item
    @State private var priceText = ""
    @State private var ref: String?
    @State private var refName: String?
    @State private var saving = false
    @State private var searchText = ""
    @State private var found: [SearchResult] = []
    @State private var searchTask: Task<Void, Never>?
    @State private var failed = false
    private static let other = "\u{1}other"

    private var currency: String { SymbolInfo.currency(item.symbol) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(item.name).font(.body.weight(.semibold)).lineLimit(1)
            Text(t("No live quote for this listing. Enter the current price, e.g. from your broker."))
                .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                TextField(t("Price"), text: $priceText).textFieldStyle(.roundedBorder).frame(width: 110)
                    .onSubmit(save)
                Text(currency).foregroundStyle(.secondary)
            }
            Picker(t("Follows"), selection: $ref) {
                ForEach(ManualQuote.refs, id: \.name) { r in Text(t(r.name)).tag(r.symbol) }
                if let ref, ref != Self.other, !ManualQuote.refs.contains(where: { $0.symbol == ref }) {
                    Text(refName ?? ref).tag(Optional(ref))
                }
                Divider()
                Text(t("Other value…")).tag(Optional(Self.other))
            }
            .onChange(of: ref) { _, new in
                failed = false
                if ManualQuote.refs.contains(where: { $0.symbol == new }) { refName = nil }
            }
            if ref == Self.other {
                TextField(t("Search stock, ETF, symbol or ISIN"), text: $searchText).textFieldStyle(.roundedBorder)
                    .onChange(of: searchText) { _, q in search(q) }
                ForEach(found.prefix(5)) { r in
                    Button {
                        ref = r.symbol; refName = r.name; searchText = ""; found = []
                    } label: {
                        HStack {
                            Text(r.name).lineLimit(1)
                            Spacer()
                            Text(r.symbol).foregroundStyle(.secondary)
                        }
                        .font(.subheadline).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            if failed {
                Text(t("No quote for this reference. Please choose another one."))
                    .font(.subheadline).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            Text(t("The price then moves with the chosen reference until you change it."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                if store.manualQuotes[item.symbol] != nil {
                    Button(t("Remove"), role: .destructive) {
                        store.removeManual(item.symbol); store.manualEdit = nil
                    }
                }
                Spacer()
                Button(t("Cancel")) { store.manualEdit = nil }
                Button(t("Save"), action: save).keyboardShortcut(.defaultAction)
                    .disabled(saving || (parseNumber(priceText) ?? 0) <= 0 || ref == Self.other)
            }
        }
        .padding(14).frame(width: 290)
        .onAppear {
            if let m = store.manualQuotes[item.symbol] {
                ref = m.ref; refName = m.refName
                let now = store.quotes[item.symbol]?.price ?? m.price
                priceText = Fmt.number(now)
            } else {
                ref = Store.suggestedRef(item.name)
            }
        }
    }

    private func save() {
        guard let p = parseNumber(priceText), p > 0, !saving, ref != Self.other else { return }
        saving = true
        Task {
            let ok = await store.setManual(item.symbol, price: p, ref: ref, refName: refName)
            saving = false
            if ok { store.manualEdit = nil } else { failed = true }
        }
    }

    private func search(_ q: String) {
        searchTask?.cancel()
        let text = q.trimmingCharacters(in: .whitespaces)
        guard text.count >= 2 else { found = []; return }
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            let r = (try? await Market.search(text)) ?? []
            if !Task.isCancelled { found = r.filter { $0.symbol != item.symbol } }
        }
    }
}

struct Sparkline: Shape {
    let values: [Double]
    let baseline: Double

    func path(in rect: CGRect) -> Path {
        let lo = min(values.min() ?? 0, baseline), hi = max(values.max() ?? 1, baseline)
        let span = max(hi - lo, 0.0001)
        var p = Path()
        for (i, v) in values.enumerated() {
            let pt = CGPoint(x: rect.width * CGFloat(i) / CGFloat(values.count - 1),
                             y: rect.height * (1 - CGFloat((v - lo) / span)))
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        return p
    }
}
