//
//  AudioOutputWatcher.swift
//  Hatch
//
//  Shows a pill when the sound output changes: wired EarPods into the
//  headphone jack, USB-C EarPods, Bluetooth earbuds, back to speakers.
//  Purely event driven through CoreAudio listeners; it never polls.
//

import CoreAudio
import Foundation
import SwiftUI

@MainActor
final class AudioOutputWatcher {
    static let shared = AudioOutputWatcher()

    private var watchedDevice: AudioDeviceID = 0
    private var started = false
    private var lastAnnounced: String?

    private let queue = DispatchQueue.main

    private lazy var defaultDeviceListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        Task { @MainActor in self?.defaultDeviceChanged() }
    }

    private lazy var dataSourceListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        Task { @MainActor in self?.announceCurrentRoute() }
    }

    private init() {}

    func start() {
        guard !started else { return }
        started = true
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, defaultDeviceListener)
        watch(device: Self.defaultOutputDevice())
        lastAnnounced = routeName() // remember the starting route, don't announce it
    }

    private func defaultDeviceChanged() {
        watch(device: Self.defaultOutputDevice())
        announceCurrentRoute()
    }

    /// The headphone jack doesn't add a device; it flips the built-in output's data source.
    private func watch(device: AudioDeviceID) {
        var address = Self.address(kAudioDevicePropertyDataSource, scope: kAudioDevicePropertyScopeOutput)
        if watchedDevice != 0 {
            AudioObjectRemovePropertyListenerBlock(watchedDevice, &address, queue, dataSourceListener)
        }
        watchedDevice = device
        guard device != 0, AudioObjectHasProperty(device, &address) else { return }
        AudioObjectAddPropertyListenerBlock(device, &address, queue, dataSourceListener)
    }

    private func announceCurrentRoute() {
        guard let name = routeName(), name != lastAnnounced else { return }
        lastAnnounced = name
        let transport = Self.transportType(watchedDevice)
        if transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE {
            // Bluetooth earbuds/headphones get the full connect card with battery.
            HatchActivityCenter.shared.showDeviceCard(name: name, device: nil)
            Task { @MainActor in
                let devices = await BluetoothBatteryReader.connectedDevices()
                let match = devices.first { $0.name == name } ?? devices.first { name.contains($0.name) || $0.name.contains(name) }
                if let match, HatchActivityCenter.shared.deviceCard?.name == name {
                    HatchActivityCenter.shared.updateDeviceCard(device: match)
                }
            }
            return
        }
        let (symbol, title) = Self.describe(device: watchedDevice, name: name)
        HatchActivityCenter.shared.show(
            HatchActivity(symbol: symbol, tint: .white, title: title, detail: name),
            for: 2.6
        )
    }

    private func routeName() -> String? {
        guard watchedDevice != 0 else { return nil }
        if let source = Self.dataSourceName(watchedDevice) { return source }
        return Self.deviceName(watchedDevice)
    }

    // MARK: - CoreAudio helpers

    private static func describe(device: AudioDeviceID, name: String) -> (String, String) {
        let lower = name.lowercased()
        let transport = transportType(device)
        if lower.contains("airpods") { return ("airpodspro", "Connected") }
        if lower.contains("headphone") || lower.contains("earpods") { return ("headphones", "Plugged in") }
        if transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE {
            return ("headphones", "Connected")
        }
        if transport == kAudioDeviceTransportTypeUSB { return ("cable.connector", "Connected") }
        if transport == kAudioDeviceTransportTypeHDMI || transport == kAudioDeviceTransportTypeDisplayPort {
            return ("tv", "Sound on")
        }
        return ("speaker.wave.2.fill", "Sound on")
    }

    private static func address(_ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func defaultOutputDevice() -> AudioDeviceID {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        return status == noErr ? id : 0
    }

    private static func deviceName(_ device: AudioDeviceID) -> String? {
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var address = address(kAudioObjectPropertyName, scope: kAudioObjectPropertyScopeGlobal)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &name) == noErr,
              let value = name?.takeRetainedValue() else { return nil }
        return value as String
    }

    private static func transportType(_ device: AudioDeviceID) -> UInt32 {
        var type: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = address(kAudioDevicePropertyTransportType, scope: kAudioObjectPropertyScopeGlobal)
        AudioObjectGetPropertyData(device, &address, 0, nil, &size, &type)
        return type
    }

    /// "Headphones" or "MacBook Pro Speakers" for the built-in output.
    private static func dataSourceName(_ device: AudioDeviceID) -> String? {
        var sourceID: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = address(kAudioDevicePropertyDataSource, scope: kAudioDevicePropertyScopeOutput)
        guard AudioObjectHasProperty(device, &address),
              AudioObjectGetPropertyData(device, &address, 0, nil, &size, &sourceID) == noErr else { return nil }

        var name: Unmanaged<CFString>?
        var nameAddress = Self.address(kAudioDevicePropertyDataSourceNameForIDCFString, scope: kAudioDevicePropertyScopeOutput)
        let status: OSStatus = withUnsafeMutablePointer(to: &sourceID) { sourcePtr in
            withUnsafeMutablePointer(to: &name) { namePtr in
                var translation = AudioValueTranslation(
                    mInputData: UnsafeMutableRawPointer(sourcePtr),
                    mInputDataSize: UInt32(MemoryLayout<UInt32>.size),
                    mOutputData: UnsafeMutableRawPointer(namePtr),
                    mOutputDataSize: UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
                )
                var translationSize = UInt32(MemoryLayout<AudioValueTranslation>.size)
                return AudioObjectGetPropertyData(device, &nameAddress, 0, nil, &translationSize, &translation)
            }
        }
        guard status == noErr, let value = name?.takeRetainedValue() else { return nil }
        return value as String
    }
}
