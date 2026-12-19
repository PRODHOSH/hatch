//
//  HatchFeatures.swift
//  Hatch
//
//  Feature switches. The shelf (file drops and AirDrop) is switched off in
//  Hatch for good; clipboard history is opt-in from Settings.
//

import Defaults

enum HatchFeatures {
    /// Boring Notch's shelf: drag files onto the notch, AirDrop them. Off in Hatch.
    static let shelf = false
}

extension Defaults.Keys {
    /// Clipboard history tab. Off until the user turns it on in Settings.
    static let hatchClipboard = Key<Bool>("hatchClipboard", default: false)
}
