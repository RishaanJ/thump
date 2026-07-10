//
//  Sounds.swift
//  Thump
//
//  Tiny helper for playing built-in system sounds at low volume.
//

import AppKit

enum Sounds {
    private static var cache: [String: NSSound] = [:]

    static func play(_ name: String, volume: Float = 0.4) {
        let sound: NSSound
        if let cached = cache[name] {
            sound = cached
        } else if let loaded = NSSound(named: name) {
            cache[name] = loaded
            sound = loaded
        } else {
            return
        }
        sound.stop()
        sound.volume = volume
        sound.play()
    }
}
