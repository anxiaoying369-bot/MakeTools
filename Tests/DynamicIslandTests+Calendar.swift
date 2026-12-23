import AppKit
import Foundation

extension DynamicIslandTests {
    static func testCalendarCountdown() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!

        func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
        }

        let now = date(2024, 3, 10, hour: 23)
        let tomorrow = CountdownDay(date: date(2024, 3, 11), calendar: calendar)
        let yesterday = CountdownDay(date: date(2024, 3, 9), calendar: calendar)
        let today = CountdownDay(date: now, calendar: calendar)
        check(tomorrow.days(from: now, calendar: calendar) == 1, "Countdown should cross midnight on a DST day")
        check(yesterday.days(from: now, calendar: calendar) == -1, "Elapsed days should count calendar dates across DST")
        check(today.days(from: date(2024, 3, 10, hour: 0), calendar: calendar) == 0, "Different times today should count as zero")
        check(CountdownDay(date: date(2024, 3, 1), calendar: calendar).days(from: date(2024, 2, 28), calendar: calendar) == 2,
              "Countdown should include the leap day")
        check(CalendarCountdown.status(for: -3) == "已过去 3 天", "Past dates should show elapsed days")
        check(CalendarCountdown.status(for: 2) == "还有 2 天", "Future dates should show remaining days")
        check(CalendarCountdown.status(for: 0) == "就是今天", "Today should have a dedicated status")

        let events = [
            CalendarCountdownEvent(id: UUID(), title: "Past", day: yesterday),
            CalendarCountdownEvent(id: UUID(), title: "Tomorrow", day: tomorrow),
            CalendarCountdownEvent(id: UUID(), title: "Today", day: today, theme: .deadline, repeatRule: .oneTime)
        ]
        check(CalendarCountdown.orderedEvents(events, now: now, calendar: calendar).map(\.event.title) == ["Today", "Tomorrow", "Past"],
              "Upcoming events should appear first, then elapsed events")
        check(CalendarCountdown.todayEvents(events, now: now, calendar: calendar).map(\.title) == ["Today"],
              "todayEvents should return only events with 0 days remaining")

        // Yearly Gregorian repeat (including Feb 29 leap-day clamping)
        let yearlyBirthday = CalendarCountdownEvent(
            id: UUID(), title: "Birthday", day: CountdownDay(year: 2020, month: 3, day: 10), repeatRule: .yearlyGregorian
        )
        check(CalendarCountdown.daysRemaining(for: yearlyBirthday, now: now, calendar: calendar) == 0,
              "Yearly Gregorian event on today's month/day should reach 0 days")
        let passedYearly = CalendarCountdownEvent(
            id: UUID(), title: "PassedYearly", day: CountdownDay(year: 2020, month: 3, day: 9), repeatRule: .yearlyGregorian
        )
        check(CalendarCountdown.daysRemaining(for: passedYearly, now: now, calendar: calendar) == 364,
              "Yearly Gregorian event that passed yesterday should roll over to next year")
        let leapDayEvent = CalendarCountdownEvent(
            id: UUID(), title: "Leap", day: CountdownDay(year: 2024, month: 2, day: 29), repeatRule: .yearlyGregorian
        )
        check(CalendarCountdown.occurs(leapDayEvent, on: CountdownDay(year: 2025, month: 2, day: 28), calendar: calendar),
              "Feb 29 yearly event should clamp to Feb 28 in non-leap years")

        // Backward compatibility with legacy JSON lacking theme & repeatRule
        let legacyJSON = #"[{"id":"00000000-0000-0000-0000-000000000001","title":"Legacy","day":{"year":2024,"month":3,"day":10}}]"#.data(using: .utf8)!
        let decodedLegacy = try? JSONDecoder().decode([CalendarCountdownEvent].self, from: legacyJSON)
        check(decodedLegacy?.first?.effectiveTheme == .celebration && decodedLegacy?.first?.effectiveRepeatRule == .oneTime,
              "Legacy countdown events should decode with default celebration theme and one-time repeat")

        // Dismissal store (scoped to a single calendar day)
        let dismissSuite = "MakeTools.CountdownDismissalTests.\(UUID().uuidString)"
        let dismissDefaults = UserDefaults(suiteName: dismissSuite)!
        defer { dismissDefaults.removePersistentDomain(forName: dismissSuite) }
        let dismissal = CountdownDismissalStore(defaults: dismissDefaults)
        let todayID = events[2].id
        check(dismissal.dismissedIDs(for: today).isEmpty, "Fresh dismissal store should have no dismissed IDs")
        dismissal.dismiss(todayID, on: today)
        check(dismissal.dismissedIDs(for: today).contains(todayID), "Dismissed event should stay hidden for today")
        check(dismissal.dismissedIDs(for: tomorrow).isEmpty, "Dismissal should automatically expire on the next day")
        dismissal.restoreAll(on: today)
        check(dismissal.dismissedIDs(for: today).isEmpty, "Restoring should clear today's dismissals")

        // IslandGeometry stacking with collapsedCountdownCardRect and collapsedShelfRect
        let screen = NSRect(x: 0, y: 0, width: 1512, height: 982)
        let cardOnly = IslandGeometry.compute(
            screenFrame: screen, safeAreaTop: 37, notchWidth: 180, style: .auto, state: .collapsed,
            collapsedCountdownWidth: 280
        )
        check(cardOnly.collapsedCountdownCardRect?.height == IslandGeometry.collapsedCountdownCardHeight,
              "Collapsed island should allocate a 44pt countdown card rect below the pill")
        check((cardOnly.collapsedCountdownCardRect?.maxY ?? 0) < cardOnly.pillRect.minY,
              "Countdown theme card must sit cleanly below the collapsed pill")

        let stacked = IslandGeometry.compute(
            screenFrame: screen, safeAreaTop: 37, notchWidth: 180, style: .auto, state: .collapsed,
            collapsedFileCount: 2, collapsedCountdownWidth: 280
        )
        check(stacked.collapsedCountdownCardRect != nil && stacked.collapsedShelfRect != nil,
              "Countdown theme card and collapsed file shelf should coexist")
        check((stacked.collapsedShelfRect?.maxY ?? 0) < (stacked.collapsedCountdownCardRect?.minY ?? 0)
              && (stacked.collapsedCountdownCardRect?.maxY ?? 0) < stacked.pillRect.minY,
              "Vertical stack order should be pill (top) -> countdown card (middle) -> file shelf (bottom)")

        let expandedWithCard = IslandGeometry.compute(
            screenFrame: screen, safeAreaTop: 37, notchWidth: 180, style: .auto, state: .expanded,
            collapsedCountdownWidth: 280
        )
        check(expandedWithCard.collapsedCountdownCardRect == nil,
              "Expanded state should hide the collapsed countdown card")

        let suite = "MakeTools.CalendarCountdownTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = CalendarCountdownStore(defaults: defaults)
        check(store.load().isEmpty, "A fresh calendar should have no user events")
        do {
            try store.save(events)
            check(store.load() == events, "The calendar should persist local dates, titles, and event identities")
        } catch {
            check(false, "Calendar event persistence failed: \(error)")
        }

        check(DynamicIslandMaterial.restored("frostedGlass").usesBackdrop,
              "Frosted Glass should retain its backdrop when restoring settings")
        check(DynamicIslandMaterial.restored(nil) == .midnight && DynamicIslandMaterial.restored("unknown") == .midnight,
              "Older settings and invalid materials should restore to Midnight Blue")
        check(IslandExpandedLayout.shelfLeft.usesGrid(cardCount: 3, hasShelf: false),
              "Hiding the shelf should leave enough width for three remaining cards")

        let bento = IslandExpandedLayout.shelfRight.bodySize(cardCount: 5, hasShelf: true)
        check(bento.height == 309, "A fourth compact card should enlarge both bento columns")
        check(IslandExpandedLayout.shelfRight.usesGrid(cardCount: 4, hasShelf: false),
              "Four compact cards should wrap into two columns when the shelf is disabled")
    }

    static func testSystemCalendarDates() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        func day(_ number: Int) -> DateInterval {
            let date = calendar.date(from: DateComponents(year: 2024, month: 3, day: number))!
            return calendar.dateInterval(of: .day, for: date)!
        }

        let allDay = SystemCalendarEvent(title: "Conference", calendarName: "Work",
                                         start: day(9).start, end: day(10).end, isAllDay: true)
        check(allDay.occurs(in: day(9)) && allDay.occurs(in: day(10)),
              "Multi-day events should appear on each day, including a DST transition")
        check(!allDay.occurs(in: day(8)) && !allDay.occurs(in: day(11)),
              "An event ending at midnight should not appear on the following day")
        let point = SystemCalendarEvent(title: "Milestone", calendarName: "Work",
                                        start: day(10).start, end: day(10).start, isAllDay: false)
        check(point.occurs(in: day(10)), "A zero-duration event should appear on its start date")

        let dateOnly = SystemCalendarReminder(title: "All day", listName: "Inbox",
                                              dueComponents: DateComponents(timeZone: .gmt, year: 2024, month: 3, day: 10),
                                              calendar: calendar)
        check(dateOnly.due.map { day(10).contains($0) } == true && !dateOnly.hasDueTime,
              "A date-only reminder should keep its civil date when viewed in another time zone")
        let timed = SystemCalendarReminder(title: "Timed", listName: "Inbox",
                                           dueComponents: DateComponents(timeZone: .gmt, year: 2024, month: 3, day: 11, hour: 1),
                                           calendar: calendar)
        check(timed.due.map { day(10).contains($0) } == true && timed.hasDueTime,
              "A timed reminder should use its designated time zone")
        let floating = SystemCalendarReminder(title: "Floating", listName: "Inbox",
                                              dueComponents: DateComponents(year: 2024, month: 3, day: 11, hour: 1),
                                              calendar: calendar)
        check(floating.due.map { day(11).contains($0) } == true && floating.hasDueTime,
              "A floating timed reminder should use the local time zone")
        let undated = SystemCalendarReminder(title: "Someday", listName: "Inbox", dueComponents: nil, calendar: calendar)
        check(undated.due == nil && !undated.hasDueTime, "An undated reminder should not be assigned a day")
    }

    static func testHolidayDataAndLunarCalendar() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let lunar = CalendarCountdown.lunarCalendar(timeZone: calendar.timeZone)
        let today = CountdownDay(isoDate: "2026-10-01")!
        let now = today.date(in: calendar)!
        let grid = CalendarCountdown.monthGrid(containing: now, calendar: calendar)
        check(grid.count == 42, "Calendar should show six complete weeks")
        check(calendar.component(.weekday, from: grid[0]) == 2, "Calendar should begin on a Monday")
        let sundayGrid = CalendarCountdown.monthGrid(containing: now, calendar: calendar, firstWeekday: 1)
        check(sundayGrid.count == 42 && calendar.component(.weekday, from: sundayGrid[0]) == 1,
              "Regions that start the week on Sunday should show Sunday as the first column")
        check(CountdownDay(isoDate: "2026-02-29") == nil, "Holiday decoder should reject nonexistent days")
        let newYear = CountdownDay(isoDate: "2026-02-17")!.date(in: calendar)!
        check(CalendarCountdown.lunarLabel(for: newYear, calendar: lunar, includingMonth: true) == "正月初一",
              "Lunar conversion should show the Chinese New Year date")
        let leapMonth = CountdownDay(isoDate: "2025-07-25")!.date(in: calendar)!
        check(CalendarCountdown.lunarLabel(for: leapMonth, calendar: lunar) == "闰六月",
              "The month grid should distinguish a lunar leap month")
        let months2025 = CalendarCountdown.lunarYearStartingIn(2025, gregorian: calendar)
        check(months2025.count == 13 && months2025.contains { calendar.isDate($0, inSameDayAs: leapMonth) },
              "The lunar editor should enumerate the leap month separately")
        let months2026 = CalendarCountdown.lunarYearStartingIn(2026, gregorian: calendar)
        check(months2026.count == 12 && months2026.first.map { calendar.isDate($0, inSameDayAs: newYear) } == true,
              "The lunar editor should start with the correct new year")


        let json = """
        {"year":2026,"days":[{"name":"国庆节","date":"2026-10-01","isOffDay":true},
        {"name":"国庆节","date":"2026-10-02","isOffDay":true},
        {"name":"国庆节","date":"2026-10-10","isOffDay":false},
        {"name":"元旦","date":"2027-01-01","isOffDay":true}]}
        """
        let year = try! JSONDecoder().decode(HolidayYear.self, from: Data(json.utf8))
        check(year.validatedDays(for: 2025) == nil, "A holiday dataset cannot be saved under a different year")
        let days = year.validatedDays(for: 2026) ?? []
        check(days.count == 4 && days.contains { !$0.isOffDay }, "The data should preserve makeup workdays and cross-year dates")
        let nationalJSON = """
        [
          {"date":"2026-01-01","localName":"元日","name":"New Year's Day","countryCode":"JP","global":true,"types":["Public"]},
          {"date":"2026-01-02","localName":"地域の休み","name":"Regional Holiday","countryCode":"JP","global":false,"types":["Public"]},
          {"date":"2026-01-03","localName":"記念日","name":"Observance","countryCode":"JP","global":true,"types":["Observance"]},
          {"date":"2026-07-04","localName":"Independence Day","name":"Independence Day","countryCode":"US","global":true,"types":["Public"]}
        ]
        """
        let japan = InternationalHoliday.nationalHolidays(from: Data(nationalJSON.utf8), year: 2026, country: "JP")
        check(japan?.validatedDays(for: 2026)?.map(\.name) == ["元日"],
              "The holiday feed should only include nationwide public holidays for the selected country")
        check(japan?.validatedDays(for: 2026, preferEnglish: true)?.map(\.name) == ["New Year's Day"],
              "The holiday feed should preserve an English name where available")
        let suite = "MakeTools.HolidayTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let encoder = JSONEncoder()
        let china = HolidayCalendar.CachedYear(updatedAt: now, holidays: year)
        defaults.set(try! encoder.encode([2026: china]), forKey: "MakeTools.DynamicIsland.chinaHolidays")
        defaults.set(try! encoder.encode(["JP": [2026: HolidayCalendar.CachedYear(updatedAt: now, holidays: japan!)]]),
                     forKey: "MakeTools.DynamicIsland.regionalHolidays")
        let holidays = HolidayCalendar(defaults: defaults, systemRegion: { "CN" })
        defaults.set("ZZ", forKey: "MakeTools.DynamicIsland.holidayRegion")
        let invalidSelection = HolidayCalendar(defaults: defaults, systemRegion: { "CN" })
        check(invalidSelection.selectedRegion == nil && invalidSelection.region == "CN",
              "An invalid stored region should fall back to the system")
        defaults.removeObject(forKey: "MakeTools.DynamicIsland.holidayRegion")
        let japanNewYear = CountdownDay(isoDate: "2026-01-01")!
        check(holidays.daysByDate[today] != nil, "The existing Chinese holiday cache should remain available")
        holidays.setRegion("JP")
        check(holidays.daysByDate[today] == nil && holidays.daysByDate[japanNewYear] != nil,
              "Changing regions must replace the displayed holiday cache")
        holidays.setRegion(nil)
        check(holidays.region == "CN" && holidays.daysByDate[today] != nil && holidays.daysByDate[japanNewYear] == nil,
              "Following the system should restore the system region without leaking previously selected holidays")
        let countdown = HolidayCountdown.upcoming(in: days, now: now, calendar: calendar)
        check(countdown.map(\.holiday.name) == ["国庆节", "元旦"] && countdown.first?.days == 0,
              "Holiday countdown should group the break and ignore makeup workdays")
        check(IslandExpandedCard.moving(.calendar, onto: .audio, in: IslandExpandedCard.allCases)
                == [.performance, .calendar, .audio, .focus, .serverConnections, .shelf, .bookmarks, .lanTransfer, .shortcutCommands],
              "Dragging a card earlier should preserve the relative order of other cards")
        check(IslandExpandedCard.moving(.performance, onto: .focus, in: [.performance, .audio, .focus, .calendar])
                == [.audio, .focus, .performance, .calendar],
              "Dragging a card later should put it in the target position")
    }

}
