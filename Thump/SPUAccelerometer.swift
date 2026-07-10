//
//  SPUAccelerometer.swift
//  Thump
//
//  Reads the undocumented accelerometer on Apple Silicon MacBooks.
//  The sensor is exposed by the Sensor Processing Unit as an AppleSPUHIDDevice
//  on vendor usage page 0xFF00, usage 3. Reports are 22 bytes with x/y/z as
//  little-endian Int32 at offsets 6/10/14, scaled by 1/65536 to get g's.
//

import Foundation
import IOKit.hid

final class SPUAccelerometer {
    private var manager: IOHIDManager?

    var onSample: ((_ x: Double, _ y: Double, _ z: Double) -> Void)?
    var onConnectionChange: ((Bool) -> Void)?

    /// True if macOS has granted Input Monitoring access (required to open the HID device).
    static var accessGranted: Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }

    static func requestAccess() -> Bool {
        if IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted {
            return true
        }
        return IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    }

    func start() {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        self.manager = manager

        let match: [String: Any] = [
            kIOHIDPrimaryUsagePageKey: 0xFF00,
            kIOHIDPrimaryUsageKey: 3,
        ]
        IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, deviceMatched, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, deviceRemoved, context)
        IOHIDManagerRegisterInputReportCallback(manager, reportReceived, context)

        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    func stop() {
        guard let manager else { return }
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        self.manager = nil
    }
}

// The HID manager is scheduled on the main run loop, so these C callbacks
// always fire on the main thread; assumeIsolated is safe.

private nonisolated func deviceMatched(
    context: UnsafeMutableRawPointer?, result: IOReturn, sender: UnsafeMutableRawPointer?, device: IOHIDDevice
) {
    guard let context else { return }
    MainActor.assumeIsolated {
        Unmanaged<SPUAccelerometer>.fromOpaque(context).takeUnretainedValue().onConnectionChange?(true)
    }
}

private nonisolated func deviceRemoved(
    context: UnsafeMutableRawPointer?, result: IOReturn, sender: UnsafeMutableRawPointer?, device: IOHIDDevice
) {
    guard let context else { return }
    MainActor.assumeIsolated {
        Unmanaged<SPUAccelerometer>.fromOpaque(context).takeUnretainedValue().onConnectionChange?(false)
    }
}

private nonisolated func reportReceived(
    context: UnsafeMutableRawPointer?, result: IOReturn, sender: UnsafeMutableRawPointer?,
    type: IOHIDReportType, reportID: UInt32, report: UnsafeMutablePointer<UInt8>, reportLength: CFIndex
) {
    guard let context, reportLength >= 18 else { return }

    func value(at offset: Int) -> Double {
        let raw = UInt32(report[offset])
            | UInt32(report[offset + 1]) << 8
            | UInt32(report[offset + 2]) << 16
            | UInt32(report[offset + 3]) << 24
        return Double(Int32(bitPattern: raw)) / 65536.0
    }

    let x = value(at: 6), y = value(at: 10), z = value(at: 14)
    MainActor.assumeIsolated {
        Unmanaged<SPUAccelerometer>.fromOpaque(context).takeUnretainedValue().onSample?(x, y, z)
    }
}
