import Foundation

nonisolated struct DinoSchedule {
    struct Block: Equatable {
        let slot: DaySlot
        let start: Date
    }

    var calendar = Calendar.current

    func blocks(from now: Date, count: Int) -> [Block] {
        let today = calendar.startOfDay(for: now)
        let all = (-1...2).flatMap { offset -> [Block] in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { return [] }
            return DaySlot.allCases.compactMap { slot in
                calendar.date(bySettingHour: slot.startMinute / 60, minute: slot.startMinute % 60, second: 0, of: day)
                    .map { Block(slot: slot, start: $0) }
            }
        }
        guard let current = all.lastIndex(where: { $0.start <= now }) else { return [] }
        return Array(all[current...].prefix(count))
    }

    func pool(for block: Block, in dinos: [WidgetDino]) -> [WidgetDino] {
        let weekend = calendar.isDateInWeekend(block.start)
        let fits = dinos.filter { $0.slot == nil || $0.slot == block.slot }
        let today = fits.filter { $0.days == .any || $0.days == (weekend ? .weekends : .weekdays) }
        return (today.isEmpty ? fits : today).sorted { $0.id.suffix(12) < $1.id.suffix(12) }
    }

    func pick(for block: Block, in dinos: [WidgetDino]) -> WidgetDino? {
        let pool = pool(for: block, in: dinos)
        guard !pool.isEmpty else { return nil }
        return pool[turn(on: block.start) % pool.count]
    }

    private func turn(on date: Date) -> Int {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let monday = utc.date(from: DateComponents(year: 2024, month: 1, day: 1))!
        let day = utc.dateComponents([.day], from: monday, to: utc.date(from: parts) ?? monday).day ?? 0
        let (week, weekday) = (max(day, 0) / 7, max(day, 0) % 7)
        return weekday < 5 ? week * 5 + weekday : week * 2 + weekday - 5
    }
}
