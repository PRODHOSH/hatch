//
//  HatchAccessibility.swift
//  Hatch
//
//  Recent macOS has no + button on the Accessibility page: an app only
//  shows up there after it asks. So Hatch asks as itself (not through its
//  helper), which puts "Hatch" in the list with a switch to turn on.
//

import AppKit
import ApplicationServices

enum HatchAccessibility {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt and, if asked, opens the Accessibility page.
    static func request(openSettings: Bool = true) {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        guard openSettings,
              let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }
}
