//
//  TapAction.swift
//  Thump
//
//  The actions a tap gesture can trigger, and how to run them.
//

import AppKit

enum ActionType: String, Codable, CaseIterable, Identifiable {
    case none
    case playPause
    case mute
    case missionControl
    case launchApp
    case runShortcut
    case openURL

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: "Do nothing"
        case .playPause: "Play / Pause"
        case .mute: "Mute / Unmute"
        case .missionControl: "Mission Control"
        case .launchApp: "Open app…"
        case .runShortcut: "Run Shortcut…"
        case .openURL: "Open URL…"
        }
    }

    var needsParameter: Bool {
        switch self {
        case .launchApp, .runShortcut, .openURL: true
        default: false
        }
    }

    var parameterPlaceholder: String {
        switch self {
        case .launchApp: "App name, e.g. Safari"
        case .runShortcut: "Shortcut name"
        case .openURL: "https://…"
        default: ""
        }
    }
}

struct ActionConfig: Codable, Equatable {
    var type: ActionType = .none
    var parameter: String = ""
}

enum ActionRunner {
    // NX_KEYTYPE_ constants from IOKit/hidsystem/ev_keymap.h
    private static let keyPlay: Int32 = 16
    private static let keyMute: Int32 = 7

    static func perform(_ config: ActionConfig) {
        let param = config.parameter.trimmingCharacters(in: .whitespaces)
        switch config.type {
        case .none:
            break
        case .playPause:
            postMediaKey(keyPlay)
        case .mute:
            postMediaKey(keyMute)
        case .missionControl:
            run("/usr/bin/open", ["-a", "Mission Control"])
        case .launchApp:
            guard !param.isEmpty else { return }
            run("/usr/bin/open", ["-a", param])
        case .runShortcut:
            guard !param.isEmpty else { return }
            run("/usr/bin/shortcuts", ["run", param])
        case .openURL:
            guard let url = URL(string: param) else { return }
            NSWorkspace.shared.open(url)
        }
    }

    private static func run(_ path: String, _ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        try? process.run()
    }

    /// Posts a system-defined media key event (requires Accessibility permission).
    private static func postMediaKey(_ key: Int32) {
        for down in [true, false] {
            let flags: UInt = down ? 0xa00 : 0xb00
            let data1 = Int((key << 16) | Int32(down ? 0x0a00 : 0x0b00))
            let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: flags),
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            )
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
}
