import SwiftUI
import WidgetKit

struct TravelEntry: TimelineEntry {
    let date: Date
    let moment: TravelMoment
}

struct TravelProvider: TimelineProvider {
    func placeholder(in context: Context) -> TravelEntry {
        TravelEntry(date: .now, moment: .empty)
    }

    func getSnapshot(in context: Context, completion: @escaping (TravelEntry) -> Void) {
        completion(TravelEntry(date: .now, moment: TravelTimeline.moment(at: .now, in: TravelWidgetStore.load())))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TravelEntry>) -> Void) {
        let snapshot = TravelWidgetStore.load()
        let dates = TravelTimeline.changeDates(from: .now, in: snapshot)
        let entries = dates.map { TravelEntry(date: $0, moment: TravelTimeline.moment(at: $0, in: snapshot)) }
        completion(Timeline(entries: entries, policy: .after(dates.last ?? .now + 3600)))
    }
}

struct TravelWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TravelWidgetStore.widgetKind, provider: TravelProvider()) { entry in
            TravelWidgetView(moment: entry.moment)
                .containerBackground(TravelWidgetView.night, for: .widget)
                .widgetURL(TravelWidgetStore.openURL)
        }
        .configurationDisplayName("Travel")
        .description("Next up on the trip, or days to the next one.")
        .supportedFamilies([.systemLarge])
        .contentMarginsDisabled()
    }
}

struct TravelWidgetView: View {
    static let night = Color(red: 0x03 / 255, green: 0x07 / 255, blue: 0x12 / 255)
    static let surface = Color(red: 0x1F / 255, green: 0x29 / 255, blue: 0x37 / 255)
    static let gold = Color(red: 0xFB / 255, green: 0xBF / 255, blue: 0x24 / 255)

    let moment: TravelMoment

    var body: some View {
        VStack(spacing: 0) {
            switch moment {
            case .trip(let trip, let day, let next, let later):
                band(trip.name, day.map { "Day \($0.number) of \($0.total)" + ($0.city.isEmpty ? "" : ", \($0.city)") } ?? "")
                today(day: day, next: next, later: later)
            case .upcoming(let trip, let days):
                band("Next trip", "")
                countdown(trip, days: days)
            case .empty:
                Text("Open Sunzzari to load your trips")
                    .font(serif(17, .semibold))
                    .multilineTextAlignment(.center)
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .foregroundStyle(.white)
    }

    private func serif(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    private func band(_ title: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(serif(16, .semibold)).lineLimit(1)
            Spacer(minLength: 0)
            Text(detail).font(serif(12)).opacity(0.85).lineLimit(1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(Self.surface)
    }

    private func label(_ text: String) -> some View {
        Text(text.uppercased()).font(serif(11, .bold)).kerning(0.9).foregroundStyle(Self.gold).widgetAccentable()
    }

    private func today(day: TravelSnapshot.Day?, next: TravelSnapshot.Stop?, later: [TravelSnapshot.Stop]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                if let next {
                    HStack(spacing: 5) {
                        label(next.exact ? "Next up" : "Later today")
                        Spacer(minLength: 0)
                        if let confirmed = next.confirmed {
                            dot(next.tint)
                            Text(confirmed ? "Confirmed" : "Possibility").font(serif(11)).opacity(0.85)
                        }
                    }
                    if let time = next.label { Text(time).font(serif(26, .bold)).lineLimit(1).minimumScaleFactor(0.7) }
                    Text(next.name).font(serif(15)).lineLimit(2)
                } else {
                    label("Today")
                    Text(day == nil ? "Open Sunzzari to load today" : "Nothing else planned").font(serif(17, .semibold))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Self.surface, in: RoundedRectangle(cornerRadius: 14))

            Spacer(minLength: 0)

            ForEach(Array(later.prefix(day?.hotel == nil ? 4 : 3).enumerated()), id: \.offset) { _, stop in
                row(stop.symbol, stop.label ?? "", stop.name, tint: stop.tint)
            }
            if let hotel = day?.hotel { row("bed.double.fill", "Tonight", hotel, tint: day?.hotelTint) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private func dot(_ hex: String?) -> some View {
        Circle().fill(Self.color(hex) ?? .white.opacity(0.4)).frame(width: 8, height: 8)
    }

    private static func color(_ hex: String?) -> Color? {
        guard let hex, let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) else { return nil }
        return Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }

    private func row(_ symbol: String, _ time: String, _ name: String, tint: String?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 14)).foregroundStyle(Self.gold).widgetAccentable().frame(width: 20)
            Text(time).font(serif(12)).opacity(0.75).lineLimit(1).minimumScaleFactor(0.8).frame(width: 62, alignment: .leading)
            if tint != nil { dot(tint) }
            Text(name).font(serif(14)).lineLimit(1)
            Spacer(minLength: 0)
        }
    }

    private func countdown(_ trip: TravelSnapshot.TripSummary, days: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Spacer(minLength: 0)
            Text("\(days)").font(serif(76, .bold)).foregroundStyle(Self.gold).widgetAccentable()
            Text(days == 1 ? "day" : "days").font(serif(15)).opacity(0.8)
            Text(trip.name).font(serif(24, .semibold)).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 8)
            Text(TravelTimeline.dateRange(trip)).font(serif(13)).opacity(0.8)
            Text(trip.location).font(serif(13)).opacity(0.8).lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
