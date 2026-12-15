import SwiftUI
import Charts

struct DetailView: View {
    let ref: DetailRef
    var startEditing = false
    var startAlerts = false
    var large = false
    var onClose: () -> Void = {}
    @EnvironmentObject var store: Store

    @State private var range: ChartRange = .day
    @State private var history: History?
    @State private var longHistory: [PricePoint] = []
    @State private var summary: [String: Any] = [:]
    @State private var extrasDone = false
    @State private var longError: MarketError?
    @State private var selected: Int?
    @State private var loadingChart = false
    @State private var chartError: MarketError?
    @State private var extPrice: Double?

    // Position bearbeiten
    @State private var editing = false
    @State private var editPortfolio = Store.mainPortfolio
    @State private var byAmount = false
    @State private var sharesText = ""
    @AppStorage("hideTotal") private var hideTotal = false
    @State private var buyText = ""
    @State private var amountText = ""
    @State private var investedText = ""
    @State private var amountCurrency = "USD"
    @State private var saving = false
    @State private var highlight = false
    @State private var alertHighlight = false

    // Kursalarm
    @State private var alertKind: PriceAlert.Kind = .above
    @State private var alertText = ""

    @State private var morePerformance = false
    @State private var moreStats = false

    private var item: Item { store.item(for: ref) }
    private var quote: Quote? { store.quotes[ref.symbol] }
    private var currency: String { quote?.currency ?? (history?.meta["currency"] as? String ?? "") }
    private var points: [PricePoint] { history?.points ?? [] }
    private var isTradable: Bool { !["INDEX", "CURRENCY"].contains(quote?.type ?? "") }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    priceBlock
                    Picker("", selection: $range) {
                        ForEach(ChartRange.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden()
                    chart
                    if isTradable {
                        positionSection.id("position")
                    }
                    alertsSection.id("alerts")
                    performanceSection
                    statsSection
                    NewsSection(ref: ref)
                    aboutSection
                }
                .padding(large ? 28 : 20)
                .frame(maxWidth: large ? 980 : .infinity)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.never)
            .onAppear {
                if startAlerts {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo("alerts", anchor: .top) }
                        alertHighlight = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { withAnimation { alertHighlight = false } }
                    }
                    return
                }
                guard startEditing else { return }
                beginEdit()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo("position", anchor: .top) }
                    highlight = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { withAnimation { highlight = false } }
                }
            }
        }
        .task(id: range) { await loadChart() }
        .task { await loadExtras() }
    }

    private var displayName: String {
        (summaryValue("price", "longName") as? String) ?? quote?.name ?? ref.name
    }

    // MARK: Kopf

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(displayName).font(.system(size: 20, weight: .bold)).lineLimit(2)
                Text([ref.symbol, history?.meta["fullExchangeName"] as? String, currency, instrumentType]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 2) {
                Button {
                    var it = item
                    it.favorite.toggle()
                    store.update(it)
                } label: {
                    Image(systemName: item.favorite ? "heart.fill" : "heart")
                        .foregroundStyle(item.favorite ? .primary : .secondary)
                }
                .help(t(item.favorite ? "Remove from favorites" : "Add to favorites"))
                Button { store.togglePin(item) } label: {
                    Image(systemName: item.pinned ? "pin.fill" : "pin")
                        .foregroundStyle(item.pinned ? .primary : .secondary)
                }
                .help(t(item.pinned ? "Unpin" : "Pin"))
                Button { store.toggleDefaultAlert(ref.symbol, name: displayName) } label: {
                    Image(systemName: store.hasAlert(ref.symbol) ? "bell.fill" : "bell")
                        .foregroundStyle(store.hasAlert(ref.symbol) ? .primary : .secondary)
                }
                .help(t("Price alert"))
                Button { store.broker.open() } label: { Image(systemName: "building.columns") }
                    .help(t("Open") + " " + store.broker.name)
                Button(action: onClose) { Image(systemName: "xmark") }
                    .help(t("Close") + " (Esc)")
                    .keyboardShortcut(.cancelAction)
            }
            .buttonStyle(HoverButtonStyle())
            .font(.system(size: 13))
        }
    }

    private var instrumentType: String? {
        switch quote?.type ?? (history?.meta["instrumentType"] as? String) {
        case "EQUITY": return t("Stock")
        case "ETF": return "ETF"
        case "INDEX": return "Index"
        case "MUTUALFUND": return t("Fund")
        case "CRYPTOCURRENCY": return t("Crypto")
        case "CURRENCY": return t("Currency")
        case "FUTURE": return t("Commodity")
        default: return nil
        }
    }

    // MARK: Kurs + Chart

    private var reference: Double? {
        range == .day ? (history?.previousClose ?? points.first?.close) : points.first?.close
    }

    private var marketBadge: some View {
        let state = quote?.state ?? .closed
        let (text, color): (String, Color) = {
            switch state {
            case .open: return (t("Market open"), .up)
            case .pre: return (t("Pre-market"), .orange)
            case .post: return (t("After hours"), .orange)
            case .closed: return (t("Market closed"), .secondary)
            }
        }()
        return HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text)
        }
        .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Capsule().fill(Color.primary.opacity(0.07)))
    }

    private var priceBlock: some View {
        let shown = selected.flatMap { i in points.first { $0.id == i } }
        let price = shown?.close ?? quote?.price ?? points.last?.close
        let change = (price != nil && reference != nil) ? price! - reference! : nil
        let pct = (change != nil && reference! != 0) ? change! / reference! * 100 : nil
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(price.map { Fmt.price($0, currency) } ?? "–")
                    .font(.system(size: 30, weight: .semibold)).monospacedDigit()
                Spacer()
                marketBadge
            }
            HStack(spacing: 8) {
                if let change, let pct {
                    Text("\(change >= 0 ? "+" : "")\(Fmt.number(change)) (\(Fmt.percent(pct)))")
                        .foregroundStyle(Color.trend(change))
                }
                Text(shown.map { dateLabel($0.date) } ?? rangeLabel).foregroundStyle(.secondary)
                if shown == nil, let time = quote?.time {
                    Text("· " + t("as of") + " " + time.formatted(Calendar.current.isDateInToday(time)
                        ? .dateTime.hour().minute() : .dateTime.day().month().hour().minute()))
                        .foregroundStyle(.tertiary).font(.system(size: 11))
                }
            }
            .font(.system(size: 13, weight: .medium)).monospacedDigit()
            if let ext = extPrice, let q = quote, (q.state == .pre || q.state == .post), abs(ext - q.price) > 1e-6 {
                let d = (ext / q.price - 1) * 100
                HStack(spacing: 6) {
                    Text(t(q.state == .pre ? "Pre-market" : "After hours") + ":").foregroundStyle(.secondary)
                    Text(Fmt.price(ext, currency)).fontWeight(.medium)
                    Text(Fmt.percent(d)).foregroundStyle(Color.trend(d))
                }
                .font(.system(size: 12)).monospacedDigit()
            }
            if let conv = quote.flatMap({ store.toDisplay($0.price, $0.currency) }), currency != store.displayCurrency,
               !["INDEX", "CURRENCY"].contains(quote?.type ?? "") {
                Text("≈ \(Fmt.price(conv, store.displayCurrency))")
                    .font(.system(size: 11)).foregroundStyle(.tertiary).monospacedDigit()
            }
        }
    }

    private var rangeLabel: String {
        switch range {
        case .day: return t("today")
        case .week: return t("1 week")
        case .month: return t("1 month")
        case .year: return t("1 year")
        case .max: return t("all time")
        }
    }

    private func dateLabel(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = L.locale
        switch range {
        case .day: f.setLocalizedDateFormatFromTemplate("jj:mm")
        case .week: f.setLocalizedDateFormatFromTemplate("EEE d MMM jj:mm")
        case .month, .year: f.setLocalizedDateFormatFromTemplate("d MMM yyyy")
        case .max: f.setLocalizedDateFormatFromTemplate("MMM yyyy")
        }
        return f.string(from: d)
    }

    private var chart: some View {
        let closes = points.map(\.close) + (range == .day ? [history?.previousClose].compactMap { $0 } : [])
        let lo = closes.min() ?? 0, hi = closes.max() ?? 1
        let pad = max((hi - lo) * 0.08, hi * 0.001)
        let up = (points.last?.close ?? 0) >= (reference ?? 0)
        let color = up ? Color.up : Color.down
        let alertLines = store.alerts(for: ref.symbol)
            .filter { $0.active && $0.kind != .move && $0.value >= lo - pad && $0.value <= hi + pad }

        return ZStack {
            if points.count > 1 {
                Chart {
                    ForEach(points) { p in
                        AreaMark(x: .value("i", p.id), yStart: .value("min", lo - pad), yEnd: .value("Price", p.close))
                            .foregroundStyle(LinearGradient(colors: [color.opacity(0.35), color.opacity(0.0)],
                                                            startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value("i", p.id), y: .value("Price", p.close))
                            .foregroundStyle(color)
                            .lineStyle(StrokeStyle(lineWidth: 1.8))
                    }
                    if range == .day, let pc = history?.previousClose {
                        RuleMark(y: .value("prev", pc))
                            .foregroundStyle(Color.primary.opacity(0.35))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    }
                    ForEach(alertLines) { a in
                        RuleMark(y: .value("alert", a.value))
                            .foregroundStyle(Color.primary.opacity(0.6))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 4]))
                    }
                    if let s = selected, let p = points.first(where: { $0.id == s }) {
                        RuleMark(x: .value("i", p.id)).foregroundStyle(Color.primary.opacity(0.4))
                        PointMark(x: .value("i", p.id), y: .value("Price", p.close))
                            .foregroundStyle(color).symbolSize(50)
                    }
                }
                .chartXScale(domain: 0...max(points.count - 1, 1))
                .chartYScale(domain: (lo - pad)...(hi + pad))
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine().foregroundStyle(Color.primary.opacity(0.08))
                        AxisValueLabel().foregroundStyle(.secondary)
                    }
                }
                .chartXSelection(value: $selected)
            } else if !loadingChart {
                Text(chartError.map { t($0.message) } ?? t("No price data")).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).font(.system(size: chartError == nil ? 13 : 11)).padding(.horizontal)
            }
            if loadingChart { ProgressView() }
        }
        .frame(height: large ? 380 : 220)
        .overlay(alignment: .bottom) {
            if let first = points.first, let last = points.last {
                HStack {
                    Text(dateLabel(first.date)); Spacer(); Text(dateLabel(last.date))
                }
                .font(.system(size: 10)).foregroundStyle(.tertiary)
                .offset(y: 16)
            }
        }
        .padding(.bottom, 10)
    }

    /// Lädt den Chart; zeigt Zwischengespeichertes sofort und aktualisiert still im Hintergrund
    private func loadChart() async {
        selected = nil
        let key = ref.symbol + "|" + range.rawValue
        if let c = store.historyCache[key] {
            history = c.value
            if Date().timeIntervalSince(c.date) < 60 { return }
        } else {
            history = nil
            loadingChart = true
        }
        let q = range.query
        chartError = nil
        do {
            let h = try await Market.history(ref.symbol, range: q.range, interval: q.interval)
            history = h
            store.historyCache[key] = (Date(), h)
        } catch let e as MarketError {
            if store.historyCache[key] == nil { history = nil; chartError = e }
        } catch {}
        loadingChart = false
    }

    private func loadExtras() async {
        let sym = ref.symbol
        if let c = store.longCache[sym] { longHistory = c.value }
        if let c = store.summaryCache[sym] { summary = c.value }
        if quote == nil, let q = try? await Market.quote(sym) { store.quotes[sym] = q }
        if let q = quote, q.state == .pre || q.state == .post { extPrice = await Market.extendedPrice(sym) }
        let fresh = { (d: Date?) in d.map { Date().timeIntervalSince($0) < 3600 } ?? false }
        if !fresh(store.longCache[sym]?.date) {
            do {
                let h = try await Market.history(sym, range: "10y", interval: "1d")
                longHistory = h.points
                store.longCache[sym] = (Date(), h.points)
            } catch let e as MarketError { longError = e } catch {}
        }
        if !fresh(store.summaryCache[sym]?.date), let sm = try? await Market.summary(sym) {
            summary = sm
            store.summaryCache[sym] = (Date(), sm)
        }
        extrasDone = true
    }

    // MARK: Position

    private func beginEdit() {
        let active = store.activePortfolio
        if active != Store.allPortfolios {
            editPortfolio = active
        } else {
            editPortfolio = item.positions.first { $0.value.shares > 0 }?.key ?? store.portfolios.first?.id ?? Store.mainPortfolio
        }
        loadEditFields()
        amountCurrency = store.displayCurrency
        byAmount = false
        editing = true
    }

    private func loadEditFields() {
        let p = item.positions[editPortfolio]
        sharesText = p.map { Fmt.shares($0.shares) } ?? ""
        buyText = p?.buyPrice.map { Fmt.number($0) } ?? ""
        amountText = ""
        investedText = ""
    }

    private func saveEdit() async {
        var fetched: Quote? = quote
        if fetched == nil { fetched = try? await Market.quote(ref.symbol) }
        guard let q = fetched else { return }
        saving = true
        defer { saving = false }
        var pos: Position?
        if byAmount {
            guard let amount = parseNumber(amountText), amount > 0,
                  let inQuoteCur = await store.convert(amount, from: amountCurrency, to: q.currency) else { return }
            let shares = inQuoteCur / q.price
            var buy: Double?
            if let inv = parseNumber(investedText), inv > 0,
               let invQ = await store.convert(inv, from: amountCurrency, to: q.currency) {
                buy = invQ / shares
            }
            pos = Position(shares: shares, buyPrice: buy)
        } else if let s = parseNumber(sharesText), s > 0 {
            pos = Position(shares: s, buyPrice: parseNumber(buyText))
        }
        store.setPosition(DetailRef(symbol: ref.symbol, name: displayName), portfolio: editPortfolio, pos)
        editing = false
    }

    private var positionEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            if store.portfolios.count > 1 {
                HStack {
                    Text(t("Portfolio")).font(.system(size: 12)).foregroundStyle(.secondary)
                    Spacer()
                    Picker("", selection: $editPortfolio) {
                        ForEach(store.portfolios) { Text($0.name).tag($0.id) }
                    }
                    .labelsHidden().frame(width: 170)
                    .onChange(of: editPortfolio) { _, _ in loadEditFields() }
                }
            }
            Picker("", selection: $byAmount) {
                Text(t("Shares")).tag(false)
                Text(t("Amount")).tag(true)
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 200)

            if byAmount {
                HStack(alignment: .bottom) {
                    field(t("Current value"), text: $amountText, prompt: Fmt.number(1250, digits: 0))
                    Picker("", selection: $amountCurrency) {
                        ForEach(Array(Set(Store.currencies + [currency])).filter { $0.count == 3 }.sorted(), id: \.self) {
                            Text($0).tag($0)
                        }
                    }
                    .labelsHidden().frame(width: 80)
                }
                field(t("Invested (optional, for gain/loss)") + " · \(amountCurrency)", text: $investedText,
                      prompt: Fmt.number(1000, digits: 0) + " " + amountCurrency)
                if let q = quote {
                    Text(t("Shares are calculated from the current price") + " (\(Fmt.price(q.price, q.currency)))")
                        .font(.system(size: 10)).foregroundStyle(.tertiary)
                }
            } else {
                field(t("Shares"), text: $sharesText, prompt: Fmt.number(10.5, digits: 1))
                field(t("Avg. buy price") + " (\(currency), " + t("optional") + ")", text: $buyText,
                      prompt: quote.map { Fmt.number($0.price) } ?? Fmt.number(100))
            }
            HStack {
                if item.positions[editPortfolio] != nil {
                    Button(t("Delete position"), role: .destructive) {
                        store.setPosition(ref, portfolio: editPortfolio, nil)
                        editing = false
                    }
                    .buttonStyle(.link).foregroundStyle(Color.down)
                }
                Spacer()
                Button(t("Cancel")) { editing = false }
                Button {
                    Task { await saveEdit() }
                } label: {
                    if saving { ProgressView().controlSize(.small) } else { Text(t("Save")) }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
            .controlSize(.small)
        }
    }

    private func field(_ label: String, text: Binding<String>, prompt: String = "") -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
            TextField("", text: text, prompt: Text(prompt).foregroundStyle(.tertiary))
                .textFieldStyle(.plain).monospacedDigit()
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                .onSubmit { Task { await saveEdit() } }
        }
    }

    private var positionSection: some View {
        let pos = store.position(item)
        return Section2(title: t("My position") + (store.portfolios.count > 1 ? " · " + store.activePortfolioName : ""),
                        trailing: editing ? nil : AnyView(
            Button(pos != nil ? t("Edit") : t("Add")) { beginEdit() }
                .buttonStyle(.link).font(.system(size: 12))
        )) {
            if editing {
                positionEditor
            } else if let p = pos, let q = quote {
                positionStats(p, q)
            } else {
                Text(t("You don't hold this yet. Use “Add” to enter shares or an amount."))
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.accentColor, lineWidth: 2).opacity(highlight ? 1 : 0))
    }

    @ViewBuilder
    private func positionStats(_ p: Position, _ q: Quote) -> some View {
        let dc = store.displayCurrency
        let disp: (Double) -> String = { v in store.toDisplay(v, q.currency).map { Fmt.price($0, dc) } ?? Fmt.price(v, q.currency) }
        let dispSigned: (Double) -> String = { v in
            store.toDisplay(v, q.currency).map { Fmt.price($0, dc, signed: true) } ?? Fmt.price(v, q.currency, signed: true)
        }
        let value = q.price * p.shares
        let h: (String) -> String = { hideTotal ? "••••" : $0 }   // Depotwert ausgeblendet
        let valueDisp = store.toDisplay(value, q.currency)
        let total = store.depotValue
        let div = store.dividends[ref.symbol]
        let base = [
            Stat(label: t("Shares"), value: h(Fmt.shares(p.shares))),
            Stat(label: t("Market value"), value: h(disp(value))),
            Stat(label: t("Avg. buy price"), value: h(p.buyPrice.map { Fmt.price($0, q.currency) } ?? "–")),
            Stat(label: t("Cost basis"), value: h(p.buyPrice.map { disp($0 * p.shares) } ?? "–")),
            Stat(label: t("Today"), value: h(dispSigned(q.change * p.shares))),
            Stat(label: t("Portfolio share"),
                 value: h((valueDisp != nil && total > 0) ? Fmt.percent(valueDisp! / total * 100).replacingOccurrences(of: "+", with: "") : "–")),
        ]
        let divStats: [Stat] = {
            guard let rate = div?.rate, rate > 0 else { return [] }
            return [
                Stat(label: t("Dividends p.a."), value: h(disp(rate * p.shares))),
                Stat(label: t("Ex-dividend"),
                     value: div?.exDate.map { $0.formatted(Date.FormatStyle(date: .abbreviated).locale(L.locale)) } ?? "–"),
            ]
        }()
        StatGrid(stats: base + divStats)
        if let b = p.buyPrice, b > 0 {
            let gain = (q.price - b) * p.shares
            HStack {
                Text(t("Gain / loss")).foregroundStyle(.secondary)
                Spacer()
                Text(h("\(dispSigned(gain))  \(Fmt.percent((q.price / b - 1) * 100))"))
                    .fontWeight(.semibold).foregroundStyle(Color.trend(gain)).monospacedDigit()
            }
            .font(.system(size: 13))
            .padding(.top, 4)
        }
    }

    // MARK: Kursalarme

    private var alertsSection: some View {
        let list = store.alerts(for: ref.symbol)
        let on = store.hasAlert(ref.symbol)
        let toggle = Toggle("", isOn: Binding(get: { on }, set: { _ in store.toggleDefaultAlert(ref.symbol, name: displayName) }))
            .toggleStyle(.switch).controlSize(.mini).labelsHidden()
        return Section2(title: t("Price alert"), trailing: AnyView(toggle)) {
            Text(on ? defaultAlertText : t("Off. Tap the bell to get a notification at your price."))
                .font(.system(size: 12)).foregroundStyle(.secondary)
            if on || !list.isEmpty {
            ForEach(list) { a in
                HStack {
                    Image(systemName: a.active ? "bell.fill" : "bell.slash")
                        .foregroundStyle(a.active ? .primary : .secondary).font(.system(size: 11))
                    Text(alertDescription(a)).font(.system(size: 12)).strikethrough(!a.active)
                    if !a.active { Text(t("triggered")).font(.system(size: 10)).foregroundStyle(.tertiary) }
                    Spacer()
                    Button { store.removeAlert(a.id) } label: { Image(systemName: "trash").font(.system(size: 11)) }
                        .buttonStyle(HoverButtonStyle()).foregroundStyle(.secondary)
                }
            }
            Text(t("Exact price alert")).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary).padding(.top, 2)
            HStack(spacing: 6) {
                Picker("", selection: $alertKind) {
                    Text(t("Price above")).tag(PriceAlert.Kind.above)
                    Text(t("Price below")).tag(PriceAlert.Kind.below)
                    Text(t("Daily move ±%")).tag(PriceAlert.Kind.move)
                }
                .labelsHidden().frame(width: 150)
                TextField(alertKind == .move ? "5" : (quote.map { Fmt.number($0.price) } ?? ""), text: $alertText)
                    .textFieldStyle(.plain).monospacedDigit()
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                    .onSubmit(addAlert)
                Button(t("Add"), action: addAlert)
                    .controlSize(.small)
                    .disabled(parseNumber(alertText) == nil)
            }
            Text(t("You'll get a notification once when the alert triggers."))
                .font(.system(size: 10)).foregroundStyle(.tertiary)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.accentColor, lineWidth: 2).opacity(alertHighlight ? 1 : 0))
    }

    /// Text wie in der Demo: „Notify me when X moves ±3% in a day or crosses Y.“
    private var defaultAlertText: String {
        let l = store.alerts(for: ref.symbol).filter(\.active)
        let move = l.first { $0.kind == .move }.map { Fmt.number($0.value) + " %" }
        let level = l.first { $0.kind != .move }.map { Fmt.price($0.value, currency) }
        switch (move, level) {
        case let (m?, p?): return String(format: t("Notify me when %@ moves ±%@ in a day or crosses %@."), displayName, m, p)
        case let (m?, nil): return String(format: t("Notify me when %@ moves ±%@ in a day."), displayName, m)
        case let (nil, p?): return String(format: t("Notify me when %@ crosses %@."), displayName, p)
        default: return ""
        }
    }

    private func alertDescription(_ a: PriceAlert) -> String {
        switch a.kind {
        case .above: return t("Price above") + " " + Fmt.price(a.value, currency)
        case .below: return t("Price below") + " " + Fmt.price(a.value, currency)
        case .move: return t("Daily move ±%") + " " + Fmt.number(a.value)
        }
    }

    private func addAlert() {
        guard let v = parseNumber(alertText) else { return }
        store.addAlert(PriceAlert(symbol: ref.symbol, name: displayName, kind: alertKind, value: v))
        alertText = ""
    }

    // MARK: Performance

    private var performanceSection: some View {
        let cal = Calendar.current, now = Date()
        let main: [(String, Date?)] = [
            (t("1 month"), cal.date(byAdding: .month, value: -1, to: now)),
            (t("YTD"), cal.date(from: cal.dateComponents([.year], from: now))),
            (t("1 year"), cal.date(byAdding: .year, value: -1, to: now)),
            (t("5 years"), cal.date(byAdding: .year, value: -5, to: now)),
        ]
        let extra: [(String, Date?)] = [
            (t("1 week"), cal.date(byAdding: .day, value: -7, to: now)),
            (t("6 months"), cal.date(byAdding: .month, value: -6, to: now)),
            (t("3 years"), cal.date(byAdding: .year, value: -3, to: now)),
            (t("10 years"), cal.date(byAdding: .year, value: -10, to: now)),
        ]
        let periods = morePerformance ? [extra[0], main[0], extra[1], main[1], main[2], extra[2], main[3], extra[3]] : main
        let last = quote?.price ?? longHistory.last?.close
        let cols = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
        return Section2(title: t("Performance"), trailing: AnyView(moreButton($morePerformance))) {
            if longHistory.isEmpty {
                if extrasDone {
                    Text(t(longError?.message ?? "No data available."))
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ProgressView().controlSize(.small)
                }
            } else {
                LazyVGrid(columns: cols, spacing: 8) {
                    ForEach(periods, id: \.0) { label, start in
                        let perf = performance(since: start, last: last)
                        VStack(spacing: 3) {
                            Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
                            Text(perf.map { Fmt.percent($0) } ?? "–")
                                .font(.system(size: 13, weight: .semibold)).monospacedDigit()
                                .foregroundStyle(perf.map { Color.trend($0) } ?? .secondary)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
                    }
                }
            }
        }
    }

    private func moreButton(_ flag: Binding<Bool>) -> some View {
        Button(t(flag.wrappedValue ? "Less" : "More")) {
            withAnimation(.easeInOut(duration: 0.2)) { flag.wrappedValue.toggle() }
        }
        .buttonStyle(.link).font(.system(size: 12))
    }

    /// Rendite vom letzten Schlusskurs vor `start` bis heute
    private func performance(since start: Date?, last: Double?) -> Double? {
        guard let start, let last, let firstDate = longHistory.first?.date else { return nil }
        guard firstDate <= start.addingTimeInterval(86400 * 5) else { return nil }  // Historie zu kurz
        let base = longHistory.last(where: { $0.date <= start })?.close ?? longHistory.first?.close
        guard let base, base > 0 else { return nil }
        return (last / base - 1) * 100
    }

    // MARK: Kennzahlen

    private func summaryValue(_ module: String, _ key: String) -> Any? {
        let v = (summary[module] as? [String: Any])?[key]
        if let d = v as? [String: Any] { return d["raw"] }
        return v
    }

    private func num(_ module: String, _ key: String) -> Double? {
        (summaryValue(module, key) as? Double) ?? (summaryValue(module, key) as? Int).map(Double.init)
    }

    /// (Hauptkennzahlen, weitere Kennzahlen)
    private var stats: ([Stat], [Stat]) {
        let m = history?.meta ?? [:]
        var main: [Stat] = [], more: [Stat] = []
        func add(_ label: String, _ v: String?, extra: Bool = false) {
            guard let v else { return }
            if extra { more.append(Stat(label: label, value: v)) } else { main.append(Stat(label: label, value: v)) }
        }
        let cur = currency
        let pct: (Double) -> String = { Fmt.percent($0 * 100).replacingOccurrences(of: "+", with: "") }
        let fund = summary["fundProfile"] as? [String: Any]
        let fees = fund?["feesExpensesInvestment"] as? [String: Any]
        add(t("Opening price"), num("summaryDetail", "open").map { Fmt.price($0, cur) })
        add(t("Prev. close"), (num("summaryDetail", "previousClose") ?? quote?.previousClose).map { Fmt.price($0, cur) })
        add(t("Day high"), ((m["regularMarketDayHigh"] as? Double) ?? num("summaryDetail", "dayHigh")).map { Fmt.price($0, cur) })
        add(t("Day low"), ((m["regularMarketDayLow"] as? Double) ?? num("summaryDetail", "dayLow")).map { Fmt.price($0, cur) })
        add(t("52W high"), ((m["fiftyTwoWeekHigh"] as? Double) ?? num("summaryDetail", "fiftyTwoWeekHigh")).map { Fmt.price($0, cur) })
        add(t("52W low"), ((m["fiftyTwoWeekLow"] as? Double) ?? num("summaryDetail", "fiftyTwoWeekLow")).map { Fmt.price($0, cur) })
        add(t("Market cap"), num("summaryDetail", "marketCap").map { Fmt.big($0) + " " + cur })
        add(t("P/E"), num("summaryDetail", "trailingPE").map { Fmt.number($0) })
        add(t("Div. yield"), (num("summaryDetail", "dividendYield") ?? num("summaryDetail", "yield")).map(pct))
        add(t("TER"), ((fees?["annualReportExpenseRatio"] as? [String: Any])?["raw"] as? Double).map(pct))
        add(t("Fund size"), num("summaryDetail", "totalAssets").map { Fmt.big($0) })
        add(t("Volume"), ((m["regularMarketVolume"] as? Double) ?? num("summaryDetail", "volume")).map { Fmt.big($0) }, extra: true)
        add(t("Avg. volume"), num("summaryDetail", "averageVolume").map { Fmt.big($0) }, extra: true)
        add(t("Forward P/E"), num("summaryDetail", "forwardPE").map { Fmt.number($0) }, extra: true)
        add(t("EPS"), num("defaultKeyStatistics", "trailingEps").map { Fmt.price($0, cur) }, extra: true)
        add(t("P/B"), num("defaultKeyStatistics", "priceToBook").map { Fmt.number($0) }, extra: true)
        add(t("Beta"), (num("summaryDetail", "beta") ?? num("defaultKeyStatistics", "beta3Year")).map { Fmt.number($0) }, extra: true)
        add(t("Issuer"), fund?["family"] as? String, extra: true)
        add(t("Category"), fund?["categoryName"] as? String, extra: true)
        return (main, more)
    }

    private var statsSection: some View {
        let (main, more) = stats
        return Section2(title: t("Key statistics"), trailing: more.isEmpty ? nil : AnyView(moreButton($moreStats))) {
            if main.isEmpty && more.isEmpty {
                if extrasDone {
                    Text(t("No data available."))
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ProgressView().controlSize(.small)
                }
            } else {
                StatGrid(stats: moreStats ? main + more : main)
            }
        }
    }

    @ViewBuilder
    private var aboutSection: some View {
        let profile = summary["assetProfile"] as? [String: Any]
        if let text = profile?["longBusinessSummary"] as? String, !text.isEmpty {
            Section2(title: t("About")) {
                let tags = [profile?["sector"] as? String, profile?["industry"] as? String,
                            profile?["country"] as? String].compactMap { $0 }
                if !tags.isEmpty {
                    Text(tags.joined(separator: " · ")).font(.system(size: 12, weight: .medium))
                }
                Text(text).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(8)
                    .textSelection(.enabled)
            }
        }
    }
}

// MARK: Bausteine

struct Section2<Content: View>: View {
    let title: String
    var trailing: AnyView? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.system(size: 15, weight: .semibold))
                Spacer()
                trailing
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct StatGrid: View {
    let stats: [Stat]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 20), GridItem(.flexible())], spacing: 8) {
            ForEach(stats) { s in
                HStack {
                    Text(s.label).foregroundStyle(.secondary)
                    Spacer()
                    Text(s.value).fontWeight(.medium).monospacedDigit().lineLimit(1)
                }
                .font(.system(size: 12))
            }
        }
    }
}
