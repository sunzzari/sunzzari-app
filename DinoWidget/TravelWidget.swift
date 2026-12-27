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
        .description("Today on the trip, or days to the next one.")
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

    /// One line of the day: a reserved stop, an assigned one, assigned ones sharing a time word, or tonight's hotel.
    private enum Row {
        case reserved(TravelSnapshot.Stop)
        case confirmed(TravelSnapshot.Stop)
        case assigned(TravelSnapshot.Stop, showsTime: Bool)
        case group(time: String, stops: [TravelSnapshot.Stop])
        case hotel(String)
    }

    /// Elisa, 2026-12-27: "if something is assigned it should go in correspoding with the time of
    /// day like if its assigned to morning and then somethin g reserved at 6:30 it shoulo before
    /// dteh 6:30". One list in the planner's time order; a reserved row stays larger and brighter.
    private static func rows(_ day: TravelSnapshot.Day, grouped: Bool) -> [Row] {
        var rows: [Row] = []
        for stop in day.stops {
            // A file written before a flag was sent has none: those count as reserved.
            if stop.confirmed != false {
                rows.append(stop.reserved == false ? .confirmed(stop) : .reserved(stop))
                continue
            }
            let label = stop.label ?? "Any time"
            if grouped {
                if case .group(let time, let stops)? = rows.last, time == label {
                    rows[rows.count - 1] = .group(time: time, stops: stops + [stop])
                } else {
                    rows.append(.group(time: label, stops: [stop]))
                }
                continue
            }
            var showsTime = true
            if case .assigned(let previous, _)? = rows.last, previous.label == stop.label { showsTime = false }
            rows.append(.assigned(stop, showsTime: showsTime))
        }
        if let hotel = day.hotel { rows.append(.hotel(hotel)) }
        return rows
    }

    private struct Fit {
        var size: CGFloat
        var stacked: Bool
        var gap: CGFloat
        var reservedLines: Int
        var grouped = false
        var groupLines: Int? = nil
    }

    private func today(day: TravelSnapshot.Day?, next: TravelSnapshot.Stop?, later: [TravelSnapshot.Stop]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let day {
                let passed: (TravelSnapshot.Stop) -> Bool = { $0 != next && !later.contains($0) }
                let upNext = day.stops.first { $0.confirmed != false && !passed($0) }

                legend.padding(.bottom, 4)
                if day.stops.isEmpty && day.hotel == nil {
                    Text("Nothing planned today").font(serif(15)).opacity(0.75)
                } else {
                    ViewThatFits(in: .vertical) {
                        list(day, Fit(size: 13, stacked: true, gap: 4, reservedLines: 2), passed: passed, upNext: upNext)
                        list(day, Fit(size: 12, stacked: true, gap: 3, reservedLines: 2), passed: passed, upNext: upNext)
                        list(day, Fit(size: 12, stacked: true, gap: 2, reservedLines: 1), passed: passed, upNext: upNext)
                        list(day, Fit(size: 12, stacked: false, gap: 2, reservedLines: 1), passed: passed, upNext: upNext)
                        list(day, Fit(size: 11, stacked: false, gap: 1, reservedLines: 1), passed: passed, upNext: upNext)
                        list(day, Fit(size: 10, stacked: false, gap: 0, reservedLines: 1), passed: passed, upNext: upNext)
                        // A day too long for one line each loses the blurbs before it loses a name.
                        list(day, Fit(size: 11, stacked: false, gap: 1, reservedLines: 1, grouped: true), passed: passed, upNext: upNext)
                        list(day, Fit(size: 11, stacked: false, gap: 0, reservedLines: 1, grouped: true, groupLines: 2), passed: passed, upNext: upNext)
                        list(day, Fit(size: 11, stacked: false, gap: 0, reservedLines: 1, grouped: true, groupLines: 1), passed: passed, upNext: upNext)
                    }
                }
                if let count = day.shortlisted, count > 0 {
                    shortlistedLine(count, city: day.city)
                        .padding(.top, 7)
                        .layoutPriority(1)
                }
                Spacer(minLength: 0)
            } else {
                Text("Open Sunzzari to load today")
                    .font(serif(17, .semibold))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
    }

    /// The level names, each written the way its rows are drawn.
    private var legend: some View {
        HStack(spacing: 14) {
            Text("RESERVED").font(serif(10, .bold)).kerning(0.9)
            Text("CONFIRMED").font(serif(10)).kerning(0.9)
            Text("ASSIGNED").font(serif(10)).kerning(0.9).opacity(0.6)
            Spacer(minLength: 0)
        }
    }

    private func list(_ day: TravelSnapshot.Day, _ fit: Fit, passed: @escaping (TravelSnapshot.Stop) -> Bool, upNext: TravelSnapshot.Stop?) -> some View {
        let rows = Self.rows(day, grouped: fit.grouped)
        return VStack(alignment: .leading, spacing: fit.gap) {
            ForEach(rows.indices, id: \.self) { index in
                switch rows[index] {
                case .reserved(let stop):
                    booked(stop.label ?? "", stop.name, note: stop.note, gold: stop == upNext, lines: fit.reservedLines)
                        .opacity(passed(stop) ? 0.45 : 1)
                case .confirmed(let stop):
                    booked(stop.label ?? "Any time", stop.name, note: stop.note, gold: stop == upNext, lines: fit.reservedLines, bold: false)
                        .opacity(passed(stop) ? 0.45 : 1)
                case .hotel(let name):
                    booked("Tonight", name, note: nil, gold: false, lines: 1)
                case .assigned(let stop, let showsTime):
                    assigned(stop, showsTime: showsTime, fit)
                        .opacity(passed(stop) ? 0.45 : 1)
                case .group(let time, let stops):
                    group(time, stops, fit)
                        .opacity(stops.allSatisfy(passed) ? 0.45 : 1)
                }
            }
        }
    }

    /// Elisa, 2026-12-27, "Build all five", row 2: the shortlisted count for the
    /// day's city; a tap opens the trip's map on those places.
    private func shortlistedLine(_ count: Int, city: String) -> some View {
        Link(destination: TravelWidgetStore.shortlistedURL) {
            HStack(spacing: 6) {
                Image(systemName: "map").font(.system(size: 11, weight: .semibold))
                Text(city.isEmpty ? "\(count) shortlisted" : "\(count) shortlisted in \(city)")
                    .font(serif(13, .semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).opacity(0.7)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Self.gold)
            .widgetAccentable()
        }
    }

    /// Reserved and the hotel: name in bold. Confirmed (going, nothing booked): same size, regular weight.
    private func booked(_ time: String, _ name: String, note: String?, gold: Bool, lines: Int, bold: Bool = true) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(time)
                .font(serif(13, gold ? .bold : .regular))
                .foregroundStyle(gold ? Self.gold : Color.white.opacity(0.75))
                .widgetAccentable(gold)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: 78, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(serif(15, bold ? .semibold : .regular)).lineLimit(lines)
                if let note { Text(note).font(serif(11.5)).opacity(0.72).lineLimit(1).minimumScaleFactor(0.85) }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
    }

    /// An assigned item with its blurb. A time word is written once for the items that share it.
    private func assigned(_ stop: TravelSnapshot.Stop, showsTime: Bool, _ fit: Fit) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(showsTime ? stop.label ?? "Any time" : "")
                .font(serif(fit.size - 1))
                .opacity(0.7)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: 78, alignment: .leading)
            if fit.stacked {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(stop.name).font(serif(fit.size)).opacity(0.68).lineLimit(1)
                        requested(stop, fit.size)
                    }
                    if let note = stop.note { Text(note).font(serif(fit.size - 1.5)).opacity(0.72).lineLimit(1).minimumScaleFactor(0.85) }
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("\(Text(stop.name))  \(Text(stop.note ?? "").font(serif(fit.size - 1)).foregroundStyle(Color.white.opacity(0.65)))")
                        .font(serif(fit.size))
                        .opacity(0.68)
                        .lineLimit(1)
                    requested(stop, fit.size)
                }
            }
            Spacer(minLength: 0)
        }
    }

    /// Assigned items that share a time word on one line: "Morning  Cafe Tomaselli, Getreidegasse walk".
    private func group(_ time: String, _ stops: [TravelSnapshot.Stop], _ fit: Fit) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(time)
                .font(serif(fit.size - 1))
                .opacity(0.7)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: 78, alignment: .leading)
            Text(stops.map { $0.requested == true ? "\($0.name) (requested)" : $0.name }.joined(separator: ", "))
                .font(serif(fit.size))
                .opacity(0.68)
                .lineLimit(fit.groupLines)
                .fixedSize(horizontal: false, vertical: fit.groupLines == nil)
            Spacer(minLength: 0)
        }
    }

    /// Reservation Pending: a booking was asked for. Says so in a word, not a colour,
    /// and never cut: a long name gives way first.
    @ViewBuilder
    private func requested(_ stop: TravelSnapshot.Stop, _ size: CGFloat) -> some View {
        if stop.requested == true {
            Text("requested").font(serif(size - 2, .semibold)).foregroundStyle(Color.orange).fixedSize()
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
