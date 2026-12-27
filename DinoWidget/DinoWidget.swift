import AppIntents
import SwiftUI
import UIKit
import WidgetKit

struct DinoTapIntent: AppIntent {
    static let title: LocalizedStringResource = "Play the dinosaurs"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        UserDefaults(suiteName: WidgetDinoStore.groupID)?.set(Date().timeIntervalSince1970, forKey: DinoProvider.tapKey)
        return .result()
    }
}

struct DinoProvider: TimelineProvider {
    static let tapKey = "dinoTap"
    private let schedule = DinoSchedule()
    private let blocksAhead = 4
    private let burstLength: TimeInterval = 2

    func placeholder(in context: Context) -> DinoEntry {
        DinoEntry(date: .now, slot: .morning, dinoID: nil, picture: nil, motion: "")
    }

    func getSnapshot(in context: Context, completion: @escaping (DinoEntry) -> Void) {
        Task {
            let (entries, _) = await entries(count: 1)
            completion(entries.first ?? placeholder(in: context))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DinoEntry>) -> Void) {
        Task {
            let (entries, complete) = await entries(count: blocksAhead)
            completion(Timeline(entries: entries, policy: complete ? .atEnd : .after(.now + 900)))
        }
    }

    private func entries(count: Int) async -> (entries: [DinoEntry], complete: Bool) {
        let now = Date()
        let dinos = WidgetDinoStore.load()
        let blocks = schedule.blocks(from: now, count: count + 1)
        let picks = blocks.prefix(count).map { schedule.pick(for: $0, in: dinos) }
        await DinoPictures.download(picks.compactMap { $0 })
        let tap = UserDefaults(suiteName: WidgetDinoStore.groupID)?.double(forKey: Self.tapKey) ?? 0
        let justTapped = now.timeIntervalSince1970 - tap < 3
        let boop = BoopStatus.recent(at: now)
        var complete = !dinos.isEmpty
        var entries: [DinoEntry] = []

        for (index, block) in blocks.prefix(count).enumerated() {
            var dino = picks[index]
            if let picked = dino, !DinoPictures.isSaved(picked) {
                complete = false
                dino = schedule.pool(for: block, in: dinos).first(where: DinoPictures.isSaved) ?? dinos.first(where: DinoPictures.isSaved)
            }
            let start = index == 0 ? now : block.start
            let still = DinoEntry(date: start, slot: block.slot, dinoID: dino?.id, picture: dino.flatMap(DinoPictures.image), motion: dino?.motion ?? "")
            let moves = (index > 0 || justTapped) && still.picture != nil
            let answered = index == 0 ? boop : nil
            guard moves || answered != nil else {
                entries.append(still)
                continue
            }
            var active = still
            active.boop = answered
            if moves {
                active.burst = Int(start.timeIntervalSince1970 * 10)
                active.tapped = index == 0
            }
            entries.append(active)
            let end = max(moves ? start + burstLength : start, answered?.visibleUntil ?? start)
            guard end < blocks.dropFirst(index + 1).first?.start ?? .distantFuture else { continue }
            entries.append(DinoEntry(date: end, slot: still.slot, dinoID: still.dinoID, picture: still.picture, motion: still.motion))
        }
        if complete, let next = blocks.dropFirst(count).first, let last = entries.last {
            entries.append(DinoEntry(date: next.start - 1, slot: last.slot, dinoID: last.dinoID, picture: last.picture, motion: last.motion))
        }
        return (entries, complete)
    }
}

enum DinoPictures {
    private static let pixels = 800

    private static func file(_ dino: WidgetDino) -> URL? {
        guard let folder = WidgetDinoStore.container?.appendingPathComponent("dinos", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = URL(string: dino.url)?.deletingPathExtension().lastPathComponent ?? dino.id
        let crop = isPadded(dino) ? "pad" : cropTop(dino).map { "top\($0)" } ?? "fill"
        return folder.appendingPathComponent("\(name)-\(crop)-\(pixels).jpg")
    }

    private static func isPadded(_ dino: WidgetDino) -> Bool {
        dino.motion.split(separator: ";").contains { $0.trimmingCharacters(in: .whitespaces) == "pad" }
    }

    // "top 0.1" in Widget Motion: a tall drawing is cut square starting a tenth of the way down.
    private static func cropTop(_ dino: WidgetDino) -> Double? {
        dino.motion.split(separator: ";").lazy.compactMap { part -> Double? in
            let words = part.split(separator: " ")
            guard words.count == 2, words[0] == "top", let top = Double(words[1]), (0...1).contains(top) else { return nil }
            return top
        }.first
    }

    static func isSaved(_ dino: WidgetDino) -> Bool {
        file(dino).map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    static func image(_ dino: WidgetDino) -> Image? {
        guard let path = file(dino)?.path, let image = UIImage(contentsOfFile: path) else { return nil }
        return Image(uiImage: image)
    }

    static func download(_ dinos: [WidgetDino]) async {
        await withTaskGroup(of: Void.self) { group in
            for dino in dinos where !isSaved(dino) {
                group.addTask { await save(dino) }
            }
        }
    }

    private static func save(_ dino: WidgetDino) async {
        let square = cropTop(dino).map { "c_crop,g_north,w_iw,h_iw,y_ih_mul_\($0)/c_fill" } ?? "c_fill"
        let crop = isPadded(dino) ? "c_pad,b_auto" : square
        let address = dino.url.replacingOccurrences(of: "/upload/", with: "/upload/\(crop),w_\(pixels),h_\(pixels),q_80,f_jpg/")
        guard let url = URL(string: address), let file = file(dino) else { return }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, UIImage(data: data) != nil else { return }
        try? data.write(to: file, options: .atomic)
    }
}

struct DinoWidget: Widget {
    private static var sizes: [WidgetFamily] {
        if #available(iOS 27.0, *) { return [.systemLarge, .systemExtraLargePortrait] }
        return [.systemLarge]
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetDinoStore.widgetKind, provider: DinoProvider()) { entry in
            DinoWidgetLayout(entry: entry)
                .containerBackground(DinoWidgetView.olive, for: .widget)
        }
        .configurationDisplayName("Our dinosaurs")
        .description("A drawing for the time of day.")
        .supportedFamilies(Self.sizes)
        .contentMarginsDisabled()
    }
}

struct DinoWidgetLayout: View {
    @Environment(\.widgetFamily) private var family
    let entry: DinoEntry

    var body: some View {
        if family == .systemLarge {
            drawing
        } else {
            VStack(spacing: 0) {
                drawing.aspectRatio(1, contentMode: .fit).layoutPriority(1)
                BoopTiles(status: entry.boop)
            }
        }
    }

    @ViewBuilder private var drawing: some View {
        if entry.picture == nil {
            DinoWidgetView(entry: entry)
        } else {
            Button(intent: DinoTapIntent()) {
                DinoWidgetView(entry: entry)
            }
            .buttonStyle(.plain)
        }
    }
}

@main
struct DinoWidgetBundle: WidgetBundle {
    var body: some Widget {
        DinoWidget()
        TravelWidget()
    }
}
