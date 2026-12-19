//
//  BluetoothBatteryReader.swift
//  Hatch
//
//  Battery levels of connected Bluetooth devices (earbuds, headphones,
//  mice, keyboards). macOS already knows them from the HFP/BLE battery
//  reports; `system_profiler` (run by the helper) hands them over in ~70 ms.
//  It only runs when something asks: a device connects, or the Stats
//  tab opens. Nothing here runs in the background.
//

import Foundation
import os

struct BluetoothBattery: Identifiable, Equatable {
    var id: String { address.isEmpty ? name : address }
    let name: String
    let address: String
    let minorType: String
    let main: Int?
    let left: Int?
    let right: Int?
    let caseLevel: Int?

    /// Single number to show: the main level, else the lower earbud.
    var level: Int? {
        if let main { return main }
        switch (left, right) {
        case let (l?, r?): return min(l, r)
        case let (l?, nil): return l
        case let (nil, r?): return r
        default: return nil
        }
    }

    var symbol: String {
        let n = name.lowercased()
        if n.contains("airpods max") { return "airpodsmax" }
        if n.contains("airpods pro") { return "airpodspro" }
        if n.contains("airpods") { return "airpods" }
        if n.contains("mouse") { return "magicmouse.fill" }
        if n.contains("keyboard") { return "keyboard.fill" }
        if n.contains("trackpad") { return "rectangle.and.hand.point.up.left.fill" }
        let t = minorType.lowercased()
        if t.contains("headphone") { return "headphones" }
        if t.contains("headset") || n.contains("bud") { return "earbuds" }
        if t.contains("gamepad") || t.contains("joystick") { return "gamecontroller.fill" }
        return "wave.3.right"
    }

    var looksLikeEarbuds: Bool {
        let n = name.lowercased()
        return symbol == "earbuds" || n.contains("bud") || n.contains("airpods") && !n.contains("max")
    }
}

enum BluetoothBatteryReader {
    private static let log = Logger(subsystem: "com.prodhosh.hatch", category: "bluetooth")

    /// Reads every connected device with a battery report. The read happens
    /// in Hatch's unsandboxed helper; the sandboxed app can't see Bluetooth details.
    static func connectedDevices() async -> [BluetoothBattery] {
        guard let data = await XPCHelperClient.shared.bluetoothDevicesJSON() else {
            log.error("Helper returned no Bluetooth data")
            return []
        }
        let devices = parse(data)
        log.info("Read \(devices.count) connected Bluetooth device(s)")
        return devices
    }

    static func parse(_ data: Data) -> [BluetoothBattery] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let controllers = root["SPBluetoothDataType"] as? [[String: Any]] else { return [] }
        var result: [BluetoothBattery] = []
        for controller in controllers {
            guard let connected = controller["device_connected"] as? [[String: Any]] else { continue }
            for entry in connected {
                for (name, value) in entry {
                    guard let info = value as? [String: Any] else { continue }
                    result.append(BluetoothBattery(
                        name: name,
                        address: info["device_address"] as? String ?? "",
                        minorType: info["device_minorType"] as? String ?? "",
                        main: percent(info["device_batteryLevelMain"]),
                        left: percent(info["device_batteryLevelLeft"]),
                        right: percent(info["device_batteryLevelRight"]),
                        caseLevel: percent(info["device_batteryLevelCase"])
                    ))
                }
            }
        }
        return result
    }

    private static func percent(_ value: Any?) -> Int? {
        guard let s = value as? String else { return nil }
        return Int(s.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces))
    }
}
