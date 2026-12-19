//
//  ClipboardSettings.swift
//  Hatch
//

import Defaults
import SwiftUI

struct ClipboardSettings: View {
    @Default(.hatchClipboard) private var enabled

    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .hatchClipboard) {
                    Text("Clipboard history")
                }
            } footer: {
                Text("Adds a Clipboard tab with the last 25 things you copied. Text only, kept in memory and never saved to disk. Passwords from password managers are skipped. Turning it off clears the list.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Clipboard")
    }
}
