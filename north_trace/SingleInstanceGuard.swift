//
//  SingleInstanceGuard.swift
//  north_trace
//
//  Ported from Helix 1 (issue DCFEE607). Only one copy of NorthTrace may run at a time: two
//  copies would both write the same store without seeing each other's changes, and the second
//  copy's connector couldn't get its port. Finder and the Dock already refuse a second
//  copy, but launching the program file directly, as Xcode does, skips that check. Changes from
//  Helix: logs through AppLog; the test-host check is the store owner's; and the hand-off
//  reopens the running copy instead of only activating it. Helix's `activate()` brought a copy
//  with every window closed to the front with nothing on screen, so a new run from Xcode looked
//  like an app that compiled but rendered nothing (found 2026-11-16). Waiting on a semaphore
//  for `openApplication` from `App.init` made that worse: the completion needs the main run
//  loop, which the wait was blocking, so it always fell through to `activate()` (found
//  2026-12-29). A debug run now asks the other copy to quit and then opens itself, so Run
//  shows this build. Any other second launch sends the Dock's reopen event.
//

import AppKit
import Core
import Darwin
import Design
import OSLog

enum SingleInstanceGuard {

    /// If another NorthTrace is already running, reopens it and quits this one. Call first thing
    /// at launch, before the store opens.
    ///
    /// Skipped in the unit-test host, which starts NorthTrace while the person's own copy may be
    /// open (the host uses an in-memory store). UI tests don't need the skip: Xcode quits any
    /// running copy before it launches the app under test.
    static func handOffIfAlreadyRunning() {
        guard !NorthTraceStore.LaunchContext.current().isUnitTestHost,
              let bundleID = Bundle.main.bundleIdentifier else { return }
        let me = NSRunningApplication.current.processIdentifier
        guard let other = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .first(where: { $0.processIdentifier != me && !$0.isTerminated }) else { return }

        // Xcode's Run is the launch Finder doesn't do. Quit the copy already open so this
        // build is the one on screen. If it won't quit (unsaved work), show that copy instead.
        if isDebugged, other.terminate() {
            AppLog.app.notice("NorthTrace is already running (pid \(other.processIdentifier, privacy: .public)); quitting it so this run can open")
            if waitUntilGone(other) { return }
            AppLog.app.error("The other NorthTrace didn't quit; handing off to it")
        }

        AppLog.app.notice("NorthTrace is already running (pid \(other.processIdentifier, privacy: .public)); handing off and quitting")
        reopen(other)
        exit(0)
    }

    /// Reopens `app` the way a click on its Dock icon does. `activate()` alone leaves a copy
    /// with every window closed showing nothing. The reopen event is what asks it to open one.
    /// Sent with no reply: this runs from `App.init`, before this process has a run loop, and
    /// this process quits immediately after.
    private static func reopen(_ app: NSRunningApplication) {
        let target = NSAppleEventDescriptor(processIdentifier: app.processIdentifier)
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(0x61657674), // 'aevt'
            eventID: AEEventID(0x72617070), // 'rapp', kAEReopenApplication
            targetDescriptor: target,
            returnID: -1,
            transactionID: 0
        )
        do {
            try event.sendEvent(options: .noReply, timeout: 1)
        } catch {
            AppLog.app.error("Couldn't reopen the running NorthTrace: \(error.localizedDescription)")
        }
        app.activate(options: [.activateAllWindows])
    }

    /// Whether a debugger is attached (Xcode's Run). `P_TRACED` is the kernel's own flag.
    private static var isDebugged: Bool {
        var info = kinfo_proc()
        var size = MemoryLayout.stride(ofValue: info)
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 else { return false }
        return (info.kp_proc.p_flag & P_TRACED) != 0
    }

    /// Polls until `app` has exited. Sleeps instead of spinning the main run loop: this is
    /// called from `App.init`, and running the loop there can open the store before the other
    /// copy has let go of it.
    private static func waitUntilGone(_ app: NSRunningApplication) -> Bool {
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline {
            if !isAlive(app) { return true }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return !isAlive(app)
    }

    private static func isAlive(_ app: NSRunningApplication) -> Bool {
        if app.isTerminated { return false }
        return kill(app.processIdentifier, 0) == 0
    }
}

/// Opens the main window from the app delegate, which has no SwiftUI environment. The main
/// window registers the action on appear; it stays after that window closes, so a later
/// reopen still has it.
@MainActor
enum MainWindowOpener {
    private static var openMain: () -> Void = {}

    static func register(_ open: @escaping () -> Void) {
        openMain = open
    }

    static func open() {
        openMain()
    }
}
