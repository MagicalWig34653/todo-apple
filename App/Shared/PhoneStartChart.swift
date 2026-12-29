#if os(iOS)
import SwiftUI
import TodoCore

/// Colours of the dark dot screen (`--screen-*` of the web app's `tokens.css`); the same in light and dark.
enum PhoneScreen {
    static let top = Color(red: 0x17 / 255, green: 0x18 / 255, blue: 0x1a / 255)
    static let bottom = Color(red: 0x0a / 255, green: 0x0b / 255, blue: 0x0c / 255)
    static let ink = Color(red: 0xf3 / 255, green: 0xf3 / 255, blue: 0xf1 / 255)
    static let ink2 = Color(red: 0xa9 / 255, green: 0xaa / 255, blue: 0xad / 255)
    static let dot = Color(red: 0x5d / 255, green: 0x5e / 255, blue: 0x63 / 255)
    static let alert = Color(.displayP3, red: 0.819, green: 0.008, blue: 0.193)
    static let badInk = Color(red: 1, green: 0x7a / 255, blue: 0x80 / 255)
}

/// The mark of the legend and of the dots: done is a filled dot, planned a ring, late a diamond.
enum PhoneChartMark { case done, planned, late }

struct PhoneLegend: View {
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { entries }
            VStack(alignment: .leading, spacing: 4) { entries }
        }
        .font(PWA.font(12, relativeTo: .caption)).foregroundStyle(PWA.muted)
    }

    @ViewBuilder private var entries: some View {
        entry(.done, "start.legend.done")
        entry(.planned, "start.legend.planned")
        entry(.late, "start.legend.late")
    }

    private func entry(_ mark: PhoneChartMark, _ title: LocalizedStringKey) -> some View {
        HStack(spacing: 5) {
            Group {
                switch mark {
                case .done: Circle().fill(PWA.text).frame(width: 8, height: 8)
                case .planned: Circle().strokeBorder(PWA.muted, lineWidth: 1.4).frame(width: 8, height: 8)
                case .late: Rectangle().fill(PWA.bad).frame(width: 7, height: 7).rotationEffect(.degrees(45))
                }
            }
            .accessibilityHidden(true)
            Text(title)
        }
    }
}

/// `dot-display.svelte` on a phone: the figure with its label above, the dots with today and the dates below.
struct PhoneDotDisplay<Figures: View>: View {
    let chart: DashboardChart
    let label: LocalizedStringKey
    let summary: String
    @ViewBuilder let figures: () -> Figures

    private static var height: CGFloat { CGFloat(DotMatrix.rows) * DotMatrix.spacing + 6 }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: String(chart.total))
                    .font(DisplayFont.font(size: 68, relativeTo: .largeTitle)).tracking(-4)
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                Text(label).font(PWA.font(13, relativeTo: .footnote)).foregroundStyle(PhoneScreen.ink2)
                figures()
            }
            GeometryReader { proxy in dots(width: proxy.size.width) }
                .frame(height: Self.height + 26 + (chart.labels.isEmpty ? 0 : 20))
                .accessibilityHidden(true)
        }
        .foregroundStyle(PhoneScreen.ink)
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(stops: [.init(color: PhoneScreen.top, location: 0), .init(color: PhoneScreen.bottom, location: 0.45)],
                           startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18.5, style: .continuous).strokeBorder(PWA.well, lineWidth: 5).padding(-5))
        .padding(5)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: summary))
    }

    @ViewBuilder private func dots(width: CGFloat) -> some View {
        let columns = Int(width / DotMatrix.spacing)
        let from = DotMatrix.plannedFrom(done: chart.series.count, planned: chart.planned.count, columns: columns)
        let todayX = chart.planned.isEmpty ? nil : CGFloat(from) * DotMatrix.spacing
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .topLeading) {
                if let todayX {
                    Text("start.today").font(PWA.mono(12)).foregroundStyle(PWA.signalInk)
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(PWA.signal, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .fixedSize()
                        .position(x: min(max(todayX, 28), width - 28), y: 11)
                }
            }
            .frame(height: 22).dynamicTypeSize(...DynamicTypeSize.xxLarge)
            Canvas { context, _ in draw(context, columns: columns, from: from) }
                .frame(height: Self.height)
            if !chart.labels.isEmpty {
                HStack {
                    ForEach(Array(chart.labels.enumerated()), id: \.offset) { index, tick in
                        if index > 0 { Spacer(minLength: 4) }
                        Text(verbatim: tick)
                    }
                }
                .font(PWA.mono(12, .regular)).foregroundStyle(PhoneScreen.ink2)
                .lineLimit(1).minimumScaleFactor(0.6).dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
        }
    }

    private func draw(_ context: GraphicsContext, columns: Int, from: Int) {
        let spacing = DotMatrix.spacing
        let values = DotMatrix.columnValues(chart.series + chart.planned, columns: columns)
        let entries = chart.series.count + chart.planned.count
        for column in 0..<columns {
            // Late items are the top dots of the first column of their entry.
            let entry = entries == 0 ? 0 : column * entries / columns
            let first = entries > 0 && column == Int((Double(entry * columns) / Double(entries)).rounded(.up))
            let lateHere = chart.late.indices.contains(entry) ? chart.late[entry] : 0
            for row in 0..<DotMatrix.rows {
                let x = spacing / 2 + Double(column) * spacing
                let y = Double(Self.height) - spacing / 2 - Double(row) * spacing
                let radius = DotMatrix.radius(row: row, value: values[column])
                let filled = radius > 1.7 && row < values[column]
                if filled, column >= from {
                    let ring = radius - 0.7
                    context.stroke(Path(ellipseIn: CGRect(x: x - ring, y: y - ring, width: ring * 2, height: ring * 2)),
                                   with: .color(PhoneScreen.ink2), lineWidth: 1.4)
                } else if filled, first, row >= values[column] - lateHere {
                    let r = radius * 1.2
                    var diamond = Path()
                    diamond.addLines([CGPoint(x: x, y: y - r), CGPoint(x: x + r, y: y), CGPoint(x: x, y: y + r), CGPoint(x: x - r, y: y)])
                    diamond.closeSubpath()
                    context.fill(diamond, with: .color(PhoneScreen.alert))
                } else {
                    context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                                 with: .color(filled ? PhoneScreen.ink : PhoneScreen.dot))
                }
            }
        }
        if !chart.planned.isEmpty {
            context.fill(Path(CGRect(x: Double(from) * spacing - 0.75, y: 0, width: 1.5, height: Self.height)), with: .color(PWA.signal))
        }
    }
}
#endif
