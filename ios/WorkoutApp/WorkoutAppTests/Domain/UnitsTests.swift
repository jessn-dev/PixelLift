import Foundation
import Testing
@testable import WorkoutApp

struct UnitsTests {
    @Test func conversionExamples() {
        #expect(Weight(value: 100, unit: .kg).converted(to: .lb).storageString == "220.5")
        #expect(Weight(value: 135, unit: .lb).converted(to: .kg).storageString == "61")
        #expect(Weight(value: 62.5, unit: .kg).converted(to: .kg).storageString == "62.5")
    }

    @Test func typedWeightsAndStorageStrings() {
        #expect(Weight(text: "62,5", unit: .kg)?.storageString == "62.5")
        #expect(Weight(text: "100.0", unit: .kg)?.storageString == "100")
        #expect(Weight(text: "", unit: .kg) == nil)
        #expect(Weight(text: "-5", unit: .kg) == nil)
    }

    /// TestFlight feedback: "." alone was logged as 0 lb.
    @Test func aWeightNeedsADigit() {
        #expect(Weight(text: ".", unit: .lb) == nil)
        #expect(Weight(text: ",", unit: .lb) == nil)
        #expect(Weight(text: "1.2.3", unit: .lb) == nil)
        #expect(Weight(text: "12a", unit: .lb) == nil)
        #expect(Weight(text: ".5", unit: .kg)?.storageString == "0.5")
        #expect(Weight(text: "52.", unit: .kg)?.storageString == "52")
        #expect(Weight(text: " 135 ", unit: .lb)?.storageString == "135")
        #expect(Weight(text: "0", unit: .lb)?.storageString == "0", "an empty bar or machine can be 0")
    }

    @Test func activityMinutes() {
        #expect(AddActivityView.totalMinutes(hours: "", minutes: "30") == 30)
        #expect(AddActivityView.totalMinutes(hours: "1.5", minutes: "") == 90)
        #expect(AddActivityView.totalMinutes(hours: "1", minutes: "5") == 65)
        #expect(AddActivityView.totalMinutes(hours: "0.0083", minutes: "") == nil) // rounds to 0
        #expect(AddActivityView.totalMinutes(hours: "11", minutes: "") == nil)     // over 600
    }
}

struct XPPreviewTests {
    /// Gregorian in a fixed zone, not `Calendar.current`: a Japanese or
    /// Islamic phone calendar read the same components as another date.
    private static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    private func day(_ d: Int, sets: Int = 20, finished: Bool = true, hour: Int = 7,
                     zone: TimeZone? = nil) -> XPPreview.Session {
        // 2026-11-16 is a Monday.
        var cal = Self.calendar
        if let zone { cal.timeZone = zone }
        let date = cal.date(from: DateComponents(year: 2026, month: 11, day: d, hour: hour))!
        return XPPreview.Session(date: date, workingSets: sets, finished: finished, timeZone: zone)
    }

    /// Each session keeps the date and week it had where it was logged: a
    /// Sunday 23:00 session in UTC-5 stays a Sunday, whatever the phone's
    /// zone is now.
    @Test func sessionsKeepTheirOwnZone() {
        let newYork = TimeZone(secondsFromGMT: -5 * 3600)!
        let tokyo = TimeZone(secondsFromGMT: 9 * 3600)!
        var phone = Self.calendar
        phone.timeZone = tokyo
        // Sun 22 Nov 23:00 in New York and Mon 23 Nov 07:00 in Tokyo: two dates, two weeks.
        let s = [day(22, hour: 23, zone: newYork), day(23, zone: tokyo)]
        #expect(XPPreview.totalXP(sessions: s, plannedGymDays: 2, calendar: phone) == 200 + 100 + 100)
    }

    @Test func attendanceAndWeeklyQuota() {
        // P = 3: tier 1 at 2 sessions (+100), tier 2 at 3 (+150).
        #expect(XPPreview.totalXP(sessions: [day(16)], plannedGymDays: 3, calendar: Self.calendar) == 100)
        #expect(XPPreview.totalXP(sessions: [day(16), day(18)], plannedGymDays: 3, calendar: Self.calendar) == 300)
        #expect(XPPreview.totalXP(sessions: [day(16), day(18), day(20)], plannedGymDays: 3, calendar: Self.calendar) == 550)
    }

    @Test func nonQualifyingSessionsEarnNothing() {
        let s = [day(16, sets: 2), day(18, finished: false)]
        #expect(XPPreview.totalXP(sessions: s, plannedGymDays: 3, calendar: Self.calendar) == 0)
        // Two sessions on one date count once.
        #expect(XPPreview.totalXP(sessions: [day(16), day(16)], plannedGymDays: 3, calendar: Self.calendar) == 100)
    }

    @Test func levelCurve() {
        #expect(XPPreview.level(for: 0) == XPPreview.Result(totalXP: 0, level: 1, intoLevel: 0, levelCost: 300))
        #expect(XPPreview.level(for: 300).level == 2)
        #expect(XPPreview.level(for: 650) == XPPreview.Result(totalXP: 650, level: 3, intoLevel: 0, levelCost: 400))
    }
}
