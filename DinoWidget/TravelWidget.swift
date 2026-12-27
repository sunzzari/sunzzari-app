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

    private struct Group {
        var time: String
        var names: [String]
        var passed: Bool
    }

    /// Possibilities that share a time word become one line: "Morning  Cafe Tomaselli, Getreidegasse walk".
    private static func groups(_ stops: [TravelSnapshot.Stop], passed: (TravelSnapshot.Stop) -> Bool) -> [Group] {
        var groups: [Group] = []
        for stop in stops {
            let time = stop.label ?? "Any time"
            if let index = groups.firstIndex(where: { $0.time == time }) {
                groups[index].names.append(stop.name)
                groups[index].passed = groups[index].passed && passed(stop)
            } else {
                groups.append(Group(time: time, names: [stop.name], passed: passed(stop)))
            }
        }
        return groups
    }

    private func today(day: TravelSnapshot.Day?, next: TravelSnapshot.Stop?, later: [TravelSnapshot.Stop]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let day {
                let passed: (TravelSnapshot.Stop) -> Bool = { $0 != next && !later.contains($0) }
                // A file written before the status was sent has no flag: those stay on top.
                let confirmed = day.stops.filter { $0.confirmed != false }
                let upNext = confirmed.first { !passed($0) }
                let open = day.stops.filter { $0.confirmed == false }
                let possible = Self.groups(open, passed: passed)
                let each = open.map { (stop: $0, passed: passed($0)) }

                if confirmed.isEmpty && day.hotel == nil {
                    Text("Nothing confirmed today").font(serif(15)).opacity(0.75)
                }
                ForEach(Array(confirmed.enumerated()), id: \.offset) { _, stop in
                    booked(stop.label ?? "", stop.name, note: stop.note, gold: stop == upNext, lines: confirmed.count > 3 || open.count > 6 ? 1 : 2)
                        .opacity(passed(stop) ? 0.45 : 1)
                }
                if let hotel = day.hotel { booked("Tonight", hotel, note: nil, gold: false, lines: 1) }

                if !possible.isEmpty {
                    Text("POSSIBILITIES").font(serif(10, .bold)).kerning(0.9).foregroundStyle(Self.gold).widgetAccentable()
                        .padding(.top, 9)
                        .padding(.bottom, 4)
                    ViewThatFits(in: .vertical) {
                        detailed(each, size: 13, stacked: true)
                        detailed(each, size: 12, stacked: true)
                        detailed(each, size: 12, stacked: false)
                        detailed(each, size: 11, stacked: false)
                        detailed(each, size: 11, stacked: false, gap: 1)
                        detailed(each, size: 10, stacked: false, gap: 1)
                        detailed(each, size: 10, stacked: false, gap: 0)
                        // A day too long for one line each loses the blurbs before it loses a name.
                        options(possible, size: 11, lines: nil)
                        options(possible, size: 11, lines: 3)
                        options(possible, size: 11, lines: 2)
                        options(possible, size: 11, lines: 1)
                    }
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

    private func booked(_ time: String, _ name: String, note: String?, gold: Bool, lines: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(time)
                .font(serif(13, gold ? .bold : .regular))
                .foregroundStyle(gold ? Self.gold : Color.white.opacity(0.75))
                .widgetAccentable(gold)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: 78, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(serif(15, .semibold)).lineLimit(lines)
                if let note { Text(note).font(serif(11.5)).opacity(0.72).lineLimit(1).minimumScaleFactor(0.85) }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
    }

    /// One possibility per line with its blurb. A time word is written once for the items that share it.
    private func detailed(_ items: [(stop: TravelSnapshot.Stop, passed: Bool)], size: CGFloat, stacked: Bool, gap: CGFloat = 3) -> some View {
        VStack(alignment: .leading, spacing: stacked ? 5 : gap) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(index > 0 && items[index - 1].stop.label == item.stop.label ? "" : item.stop.label ?? "Any time")
                        .font(serif(size - 1))
                        .opacity(0.7)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(width: 78, alignment: .leading)
                    if stacked {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.stop.name).font(serif(size)).opacity(0.9).lineLimit(1)
                            if let note = item.stop.note { Text(note).font(serif(size - 1.5)).opacity(0.72).lineLimit(1).minimumScaleFactor(0.85) }
                        }
                    } else {
                        Text("\(Text(item.stop.name))  \(Text(item.stop.note ?? "").font(serif(size - 1)).foregroundStyle(Color.white.opacity(0.65)))")
                            .font(serif(size))
                            .opacity(0.9)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .opacity(item.passed ? 0.45 : 1)
            }
        }
    }

    private func options(_ groups: [Group], size: CGFloat, lines: Int?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(group.time)
                        .font(serif(size - 1))
                        .opacity(0.7)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(width: 78, alignment: .leading)
                    Text(group.names.joined(separator: ", ")).font(serif(size)).opacity(0.9).lineLimit(lines).fixedSize(horizontal: false, vertical: lines == nil)
                    Spacer(minLength: 0)
                }
                .opacity(group.passed ? 0.45 : 1)
            }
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
