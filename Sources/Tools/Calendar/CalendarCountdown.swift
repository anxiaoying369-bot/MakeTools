import AppKit
import Foundation

struct CountdownDay: Codable, Hashable, Comparable {
    let year: Int
    let month: Int
    let day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    init(date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        year = parts.year ?? 1
        month = parts.month ?? 1
        day = parts.day ?? 1
    }

    init?(isoDate: String) {
        let parts = isoDate.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...9999).contains(year), (1...12).contains(month), (1...31).contains(day) else { return nil }
        self.year = year
        self.month = month
        self.day = day
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard let date = date(in: calendar), Self(date: date, calendar: calendar) == self else { return nil }
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    func date(in calendar: Calendar) -> Date? {
        // Noon avoids most clock changes at midnight and preserves the chosen civil date.
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
    }

    func days(from now: Date, calendar: Calendar) -> Int? {
        guard let date = date(in: calendar) else { return nil }
        return calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)
        ).day
    }
}

enum CountdownCardTheme: String, Codable, CaseIterable {
    case celebration
    case anniversary
    case deadline
    case travel
    case minimal

    var title: String {
        switch self {
        case .celebration: return L10n.text("calendar.theme.celebration", "庆典金")
        case .anniversary: return L10n.text("calendar.theme.anniversary", "纪念粉")
        case .deadline: return L10n.text("calendar.theme.deadline", "冲刺青")
        case .travel: return L10n.text("calendar.theme.travel", "森野绿")
        case .minimal: return L10n.text("calendar.theme.minimal", "星曜黑")
        }
    }

    var symbolName: String {
        switch self {
        case .celebration: return "birthday.cake.fill"
        case .anniversary: return "heart.fill"
        case .deadline: return "flag.checkered"
        case .travel: return "airplane"
        case .minimal: return "sparkles"
        }
    }

    struct VisualStyle {
        let gradientStart: NSColor
        let gradientEnd: NSColor
        let border: NSColor
        let accent: NSColor
        let badgeBackground: NSColor
        let pillText: NSColor
    }

    var visualStyle: VisualStyle {
        func rgb(_ hex: Int, alpha: CGFloat = 1) -> NSColor {
            NSColor(
                srgbRed: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255,
                alpha: alpha
            )
        }
        switch self {
        case .celebration:
            return VisualStyle(
                gradientStart: rgb(0x402912, alpha: 0.96),
                gradientEnd: rgb(0x1c1510, alpha: 0.97),
                border: rgb(0xfbbf24, alpha: 0.48),
                accent: rgb(0xfbbf24),
                badgeBackground: rgb(0xfbbf24, alpha: 0.22),
                pillText: rgb(0xfde68a)
            )
        case .anniversary:
            return VisualStyle(
                gradientStart: rgb(0x44182c, alpha: 0.96),
                gradientEnd: rgb(0x1a0f19, alpha: 0.97),
                border: rgb(0xf472b6, alpha: 0.46),
                accent: rgb(0xf472b6),
                badgeBackground: rgb(0xf472b6, alpha: 0.22),
                pillText: rgb(0xfbcfe8)
            )
        case .deadline:
            return VisualStyle(
                gradientStart: rgb(0x103042, alpha: 0.96),
                gradientEnd: rgb(0x0c1726, alpha: 0.97),
                border: rgb(0x38bdf8, alpha: 0.46),
                accent: rgb(0x38bdf8),
                badgeBackground: rgb(0x38bdf8, alpha: 0.22),
                pillText: rgb(0xbae6fd)
            )
        case .travel:
            return VisualStyle(
                gradientStart: rgb(0x10362a, alpha: 0.96),
                gradientEnd: rgb(0x0c1a18, alpha: 0.97),
                border: rgb(0x34d399, alpha: 0.46),
                accent: rgb(0x34d399),
                badgeBackground: rgb(0x34d399, alpha: 0.22),
                pillText: rgb(0xa7f3d0)
            )
        case .minimal:
            return VisualStyle(
                gradientStart: rgb(0x131e34, alpha: 0.96),
                gradientEnd: rgb(0x0c1424, alpha: 0.97),
                border: rgb(0xa3bfff, alpha: 0.34),
                accent: rgb(0x93c5fd),
                badgeBackground: rgb(0x96baff, alpha: 0.18),
                pillText: rgb(0xdbeafe)
            )
        }
    }
}

enum CountdownRepeatRule: String, Codable, CaseIterable {
    case oneTime = "none"
    case yearlyGregorian
    case yearlyLunar

    var title: String {
        switch self {
        case .oneTime: return L10n.text("calendar.repeat.none", "不重复（单次）")
        case .yearlyGregorian: return L10n.text("calendar.repeat.yearlyGregorian", "每年公历重复")
        case .yearlyLunar: return L10n.text("calendar.repeat.yearlyLunar", "每年农历重复")
        }
    }

    var shortBadge: String? {
        switch self {
        case .oneTime: return nil
        case .yearlyGregorian: return L10n.text("calendar.repeat.shortGregorian", "每年公历")
        case .yearlyLunar: return L10n.text("calendar.repeat.shortLunar", "每年农历")
        }
    }
}

struct CalendarCountdownEvent: Codable, Equatable {
    let id: UUID
    let title: String
    let day: CountdownDay
    var usesLunarCalendar: Bool? = nil
    var theme: CountdownCardTheme? = nil
    var repeatRule: CountdownRepeatRule? = nil

    var effectiveTheme: CountdownCardTheme { theme ?? .celebration }
    var effectiveRepeatRule: CountdownRepeatRule { repeatRule ?? .oneTime }
}

struct CountdownDismissalStore {
    struct Record: Codable, Equatable {
        let day: CountdownDay
        var ids: [UUID]
    }

    var defaults: UserDefaults = .standard
    private let key = "MakeTools.DynamicIsland.dismissedTodayCountdowns"

    func dismissedIDs(for day: CountdownDay) -> Set<UUID> {
        guard let record = try? defaults.decodeJSON(Record.self, forKey: key),
              record.day == day else { return [] }
        return Set(record.ids)
    }

    func dismiss(_ id: UUID, on day: CountdownDay) {
        var ids = dismissedIDs(for: day)
        ids.insert(id)
        try? defaults.encodeJSON(Record(day: day, ids: Array(ids)), forKey: key)
    }

    func restoreAll(on day: CountdownDay) {
        defaults.removeObject(forKey: key)
    }
}

enum CalendarCountdown {
    static var localCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        calendar.locale = .autoupdatingCurrent
        return calendar
    }

    static func lunarCalendar(timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .chinese)
        calendar.timeZone = timeZone
        calendar.locale = Locale(identifier: "zh_CN")
        return calendar
    }

    static func lunarYearStartingIn(_ year: Int, gregorian: Calendar) -> [Date] {
        guard let spring = gregorian.date(from: DateComponents(year: year, month: 3, day: 10, hour: 12))
        else { return [] }

        let lunar = lunarCalendar(timeZone: gregorian.timeZone)
        guard let interval = lunar.dateInterval(of: .year, for: spring) else { return [] }
        var months: [Date] = []
        var cursor = interval.start
        while cursor < interval.end {
            months.append(cursor)
            guard let next = lunar.dateInterval(of: .month, for: cursor)?.end, next > cursor else { break }
            cursor = next
        }
        return months
    }

    static func lunarLabel(for date: Date, calendar: Calendar, includingMonth: Bool = false) -> String {
        let components = calendar.dateComponents([.month, .day], from: date)
        let months = ["正", "二", "三", "四", "五", "六", "七", "八", "九", "十", "冬", "腊"]
        let digits = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]
        guard let month = components.month, (1...12).contains(month),
              let day = components.day, (1...30).contains(day) else { return "" }
        if L10n.locale.language.languageCode?.identifier != "zh" {
            let monthArgs = ["month": month.formatted(.number.locale(L10n.locale))]
            let monthName = components.isLeapMonth == true
                ? L10n.text("calendar.lunar.leapMonth", "闰{month}月", monthArgs)
                : L10n.text("calendar.lunar.month", "农历{month}月", monthArgs)
            if day == 1 && !includingMonth { return monthName }
            let dayName = L10n.text("calendar.lunar.day", "初{day}",
                                    ["day": day.formatted(.number.locale(L10n.locale))])
            return includingMonth
                ? L10n.text("calendar.lunar.date", "{month}{day}", ["month": monthName, "day": dayName])
                : dayName
        }
        let monthName = (components.isLeapMonth == true ? "闰" : "") + months[month - 1] + "月"
        if day == 1 && !includingMonth { return monthName }

        let dayName: String
        switch day {
        case 1...10: dayName = "初" + digits[day - 1]
        case 11...19: dayName = "十" + digits[day - 11]
        case 20: dayName = "二十"
        case 21...29: dayName = "廿" + digits[day - 21]
        default: dayName = "三十"
        }
        return includingMonth ? monthName + dayName : dayName
    }

    static func monthGrid(containing date: Date, calendar: Calendar, firstWeekday: Int = 2) -> [Date] {
        guard let monthStart = calendar.dateInterval(of: .month, for: date)?.start else { return [] }
        let preceding = (calendar.component(.weekday, from: monthStart) - firstWeekday + 7) % 7
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0 - preceding, to: monthStart) }
    }

    static func status(for days: Int) -> String {
        if days < 0 { return L10n.text("calendar.daysSince", "已过去 {count} 天", ["count": String(describing: -days)]) }
        if days > 0 { return L10n.text("calendar.daysRemaining", "还有 {count} 天", ["count": String(describing: days)]) }
        return L10n.text("calendar.today", "就是今天")
    }

    static func effectiveDay(
        for event: CalendarCountdownEvent, now: Date, calendar: Calendar
    ) -> CountdownDay? {
        let today = CountdownDay(date: now, calendar: calendar)
        switch event.effectiveRepeatRule {
        case .oneTime:
            return event.day
        case .yearlyGregorian:
            for year in [today.year, today.year + 1] {
                if let candidate = clampedGregorianDay(year: year, month: event.day.month, day: event.day.day, calendar: calendar),
                   candidate >= today {
                    return candidate
                }
            }
            return event.day
        case .yearlyLunar:
            guard let baseDate = event.day.date(in: calendar) else { return event.day }
            let lunar = lunarCalendar(timeZone: calendar.timeZone)
            let target = lunar.dateComponents([.month, .day], from: baseDate)
            guard let targetMonth = target.month, let targetDay = target.day else { return event.day }
            for gregorianYear in (today.year - 1)...(today.year + 2) {
                if let candidate = lunarOccurrence(
                    inGregorianYear: gregorianYear,
                    lunarMonth: targetMonth,
                    lunarDay: targetDay,
                    gregorian: calendar,
                    lunar: lunar
                ), candidate >= today {
                    return candidate
                }
            }
            return event.day
        }
    }

    static func daysRemaining(
        for event: CalendarCountdownEvent, now: Date, calendar: Calendar
    ) -> Int? {
        effectiveDay(for: event, now: now, calendar: calendar)?.days(from: now, calendar: calendar)
    }

    static func occurs(
        _ event: CalendarCountdownEvent, on day: CountdownDay, calendar: Calendar
    ) -> Bool {
        switch event.effectiveRepeatRule {
        case .oneTime:
            return event.day == day
        case .yearlyGregorian:
            return clampedGregorianDay(year: day.year, month: event.day.month, day: event.day.day, calendar: calendar) == day
        case .yearlyLunar:
            guard let baseDate = event.day.date(in: calendar),
                  let dayDate = day.date(in: calendar) else { return false }
            let lunar = lunarCalendar(timeZone: calendar.timeZone)
            let target = lunar.dateComponents([.month, .day], from: baseDate)
            let current = lunar.dateComponents([.month, .day], from: dayDate)
            guard let targetMonth = target.month, let targetDay = target.day,
                  current.month == targetMonth, current.isLeapMonth != true else { return false }
            let maxDay = lunar.range(of: .day, in: .month, for: dayDate)?.count ?? 30
            return current.day == min(targetDay, maxDay)
        }
    }

    static func orderedEvents(
        _ events: [CalendarCountdownEvent], now: Date, calendar: Calendar
    ) -> [(event: CalendarCountdownEvent, days: Int)] {
        events.compactMap { event in
            daysRemaining(for: event, now: now, calendar: calendar).map { (event: event, days: $0) }
        }.sorted { lhs, rhs in
            if lhs.days == rhs.days {
                return lhs.event.title.localizedStandardCompare(rhs.event.title) == .orderedAscending
            }
            if lhs.days < 0 && rhs.days < 0 { return lhs.days > rhs.days }
            if (lhs.days < 0) != (rhs.days < 0) { return lhs.days >= 0 }
            return lhs.days < rhs.days
        }
    }

    static func todayEvents(
        _ events: [CalendarCountdownEvent], now: Date, calendar: Calendar
    ) -> [CalendarCountdownEvent] {
        orderedEvents(events, now: now, calendar: calendar)
            .filter { $0.days == 0 }
            .map(\.event)
    }

    private static func clampedGregorianDay(
        year: Int, month: Int, day: Int, calendar: Calendar
    ) -> CountdownDay? {
        guard let monthStart = calendar.date(from: DateComponents(year: year, month: month, day: 1, hour: 12)),
              let range = calendar.range(of: .day, in: .month, for: monthStart) else { return nil }
        return CountdownDay(year: year, month: month, day: min(day, range.count))
    }

    private static func lunarOccurrence(
        inGregorianYear year: Int,
        lunarMonth: Int,
        lunarDay: Int,
        gregorian: Calendar,
        lunar: Calendar
    ) -> CountdownDay? {
        let months = lunarYearStartingIn(year, gregorian: gregorian)
        guard let monthStart = months.first(where: {
            let parts = lunar.dateComponents([.month], from: $0)
            return parts.month == lunarMonth && parts.isLeapMonth != true
        }) else { return nil }
        let maxDay = lunar.range(of: .day, in: .month, for: monthStart)?.count ?? 30
        let clampedDay = min(max(1, lunarDay), maxDay)
        guard let date = gregorian.date(byAdding: .day, value: clampedDay - 1, to: monthStart) else { return nil }
        return CountdownDay(date: date, calendar: gregorian)
    }
}

struct CalendarCountdownStore {
    var defaults: UserDefaults = .standard
    private let key = "MakeTools.DynamicIsland.calendarEvents"

    func load() -> [CalendarCountdownEvent] {
        (try? defaults.decodeJSON([CalendarCountdownEvent].self, forKey: key)) ?? []
    }

    func save(_ events: [CalendarCountdownEvent]) throws {
        try defaults.encodeJSON(events, forKey: key)
    }
}
