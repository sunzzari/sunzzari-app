import SwiftUI
import UIKit
import WidgetKit

struct DinoEntry: TimelineEntry {
    let date: Date
    let slot: DaySlot
    let dinoID: String?
    let picture: Image?
    let motion: String
    var burst: Int?
    var tapped = false
    var boop: BoopStatus?
}

struct DinoWidgetView: View {
    static let olive = Color(red: 0x28 / 255, green: 0x36 / 255, blue: 0x18 / 255)
    static let cream = Color(red: 0xFE / 255, green: 0xFA / 255, blue: 0xE0 / 255)
    private static let twelveHour = Date.VerbatimFormatStyle(
        format: "\(hour: .defaultDigits(clock: .twelveHour, hourCycle: .oneBased)):\(minute: .twoDigits)",
        timeZone: .autoupdatingCurrent, calendar: .autoupdatingCurrent
    )
    // A plain gradient turns solid white on a tinted Home Screen; a full-color image does not.
    private static let shade = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 128)).image { context in
        let colors = [UIColor.black.withAlphaComponent(0).cgColor, UIColor.black.withAlphaComponent(0.67).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) else { return }
        context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 128), options: [])
    }
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: DinoEntry
    var fixedClock: String?

    var body: some View {
        GeometryReader { geo in
            let side = max(geo.size.width, geo.size.height)
            ZStack(alignment: .topLeading) {
                (renderingMode == .fullColor ? Self.olive : .clear).overlay(alignment: .topLeading) {
                    if let picture = entry.picture {
                        ZStack(alignment: .topLeading) {
                            picture.resizable().widgetAccentedRenderingMode(.fullColor).frame(width: side, height: side)
                            if let burst = entry.burst {
                                ForEach(SceneMotion(entry.motion).particles(tapped: entry.tapped)) {
                                    ParticleView(particle: $0, side: side)
                                }
                                .id(burst)
                            }
                        }
                        .frame(width: side, height: side)
                        .offset(x: (geo.size.width - side) / 2, y: (geo.size.height - side) * 0.4)
                        .id(entry.dinoID)
                        .transition(.opacity)
                    }
                }
                caption
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 1) {
                clock.font(.custom("Fredoka", size: 40).weight(.semibold))
                Text(entry.picture == nil ? "Open Sunzzari to load the dinosaurs" : entry.slot.greeting)
                    .font(.custom("Fredoka", size: 22).weight(.semibold))
                    .contentTransition(.opacity)
            }
            .foregroundStyle(entry.picture == nil ? Self.cream : .white)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 18)
            .padding(.top, 34)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if renderingMode == .fullColor || entry.picture != nil {
                    Image(uiImage: Self.shade).resizable().widgetAccentedRenderingMode(.fullColor)
                }
            }
        }
    }

    @ViewBuilder private var clock: some View {
        if let fixedClock {
            Text(fixedClock)
        } else {
            Group {
                if [.oneToTwelve, .zeroToEleven].contains(Locale.current.hourCycle) {
                    Text(.currentDate, format: Self.twelveHour)
                } else {
                    Text(.currentDate, format: .dateTime.hour().minute())
                }
            }
            .contentTransition(.identity)
        }
    }
}
