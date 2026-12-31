import Testing
@testable import Core

/// What Settings ▸ iCloud & Data says about sync (file 108).
struct SyncDisplayTests {

    @Test func theSwitchAndThisLaunchAgree() {
        #expect(SyncDisplay(status: .syncing, switchOn: true, signedIn: true) == .syncing(signedIn: true))
        #expect(SyncDisplay(status: .syncing, switchOn: true, signedIn: false) == .syncing(signedIn: false))
        #expect(SyncDisplay(status: .turnedOff, switchOn: false, signedIn: true) == .off)
    }

    @Test func aChangedSwitchWaitsForTheNextLaunch() {
        #expect(SyncDisplay(status: .turnedOff, switchOn: true, signedIn: true) == .startsNextLaunch)
        #expect(SyncDisplay(status: .syncing, switchOn: false, signedIn: true) == .stopsNextLaunch)
    }

    @Test func testsAndFailuresSayWhy() {
        #expect(SyncDisplay(status: .runningTests, switchOn: true, signedIn: true) == .testing)
        #expect(SyncDisplay(status: .unavailable(reason: "No account"), switchOn: true, signedIn: false)
                == .unavailable(reason: "No account"))
        #expect(SyncDisplay(status: .unavailable(reason: "No account"), switchOn: false, signedIn: false) == .off)
    }
}
