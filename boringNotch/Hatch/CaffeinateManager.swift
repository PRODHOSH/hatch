//
//  CaffeinateManager.swift
//  Hatch
//
//  Keeps the Mac awake while switched on, like `caffeinate -di`.
//  Uses an IOKit power assertion: no Terminal, no child process,
//  and nothing runs at all while it's off.
//

import Foundation
import IOKit.pwr_mgt

@MainActor
final class CaffeinateManager: ObservableObject {
    static let shared = CaffeinateManager()

    @Published private(set) var isActive = false
    @Published private(set) var startedAt: Date?

    private var displayAssertion: IOPMAssertionID = 0
    private var systemAssertion: IOPMAssertionID = 0

    private init() {}

    func toggle() {
        isActive ? stop() : start()
    }

    func start() {
        guard !isActive else { return }
        let reason = "Hatch is keeping your Mac awake" as CFString
        // -d: keep the display on. -i: keep the system from idle sleeping.
        let display = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn), reason, &displayAssertion)
        let system = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn), reason, &systemAssertion)
        guard display == kIOReturnSuccess, system == kIOReturnSuccess else {
            releaseAssertions()
            return
        }
        isActive = true
        startedAt = Date()
    }

    func stop() {
        releaseAssertions()
        isActive = false
        startedAt = nil
    }

    private func releaseAssertions() {
        if displayAssertion != 0 { IOPMAssertionRelease(displayAssertion); displayAssertion = 0 }
        if systemAssertion != 0 { IOPMAssertionRelease(systemAssertion); systemAssertion = 0 }
    }
}
