import Foundation
import MontessoriCore
import Testing

struct FullAccessTests {
    let early = Date(timeIntervalSince1970: 100)
    let late = Date(timeIntervalSince1970: 200)

    @Test func nothingHeardIsUnknown() {
        #expect(FullAccess.judge(on: nil, off: nil, settingsTrip: nil) == .unknown)
    }

    @Test func keyboardWithFullAccessIsOn() {
        #expect(FullAccess.judge(on: late, off: early, settingsTrip: nil) == .on)
    }

    @Test func keyboardWithoutItAfterwardsIsOff() {
        #expect(FullAccess.judge(on: early, off: late, settingsTrip: nil) == .off)
    }

    /// A trip to Settings may have changed it, so an older "on" no longer counts.
    @Test func settingsTripForgetsAnOlderOn() {
        #expect(FullAccess.judge(on: early, off: nil, settingsTrip: late) == .unknown)
    }

    /// Turning it on in Settings, then the keyboard showing, is on again.
    @Test func keyboardAfterTheTripIsOn() {
        #expect(FullAccess.judge(on: late, off: nil, settingsTrip: early) == .on)
    }

    @Test func reportWritesTheTimeOnlyWithFullAccess() {
        let report = FullAccessReport(suiteName: nil)
        UserDefaults.standard.removeObject(forKey: "fullAccessOnAt")
        report.keyboardShowed(hasFullAccess: false, now: late)
        #expect(report.onAt == nil)
        report.keyboardShowed(hasFullAccess: true, now: late)
        #expect(report.onAt == late)
        UserDefaults.standard.removeObject(forKey: "fullAccessOnAt")
    }
}
