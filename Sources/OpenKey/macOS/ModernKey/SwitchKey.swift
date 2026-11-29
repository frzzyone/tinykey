//
//  SwitchKey.swift
//  OpenKey
//
//  The "SwitchKeyStatus" preference, as laid out in Engine.h:
//  0xFF key code · 0x100 ⌃ · 0x200 ⌥ · 0x400 ⌘ · 0x800 ⇧ · 0x1000 🌐 · 0xFF000000 display char
//

import Foundation

struct SwitchKey: Equatable {
    static let control: UInt32 = 0x100
    static let option: UInt32 = 0x200
    static let command: UInt32 = 0x400
    static let shift: UInt32 = 0x800
    static let fn: UInt32 = 0x1000
    static let noKey: UInt8 = 0xFE      // modifier-only hotkey
    static let spaceKeyCode: UInt8 = 49 // kVK_Space

    var raw: UInt32

    /// NSUserDefaults holds the C `int` sign-extended into an NSInteger.
    init(defaultsValue: Int) { raw = UInt32(truncatingIfNeeded: defaultsValue) }
    var defaultsValue: Int { Int(Int32(bitPattern: raw)) }

    func has(_ bit: UInt32) -> Bool { raw & bit != 0 }
    mutating func set(_ bit: UInt32, _ on: Bool) { if on { raw |= bit } else { raw &= ~bit } }

    var keyCode: UInt8 { UInt8(raw & 0xFF) }
    var character: UInt8 { UInt8(raw >> 24) }
    mutating func setKey(code: UInt8, character: UInt8) {
        raw = (raw & 0x00FF_FF00) | UInt32(code) | (UInt32(character) << 24)
    }

    /// A real key needs ⌃, ⌥, ⌘ or 🌐; with only ⇧ (or nothing) it would swallow normal typing.
    var isUsable: Bool {
        keyCode == Self.noKey || has(Self.control) || has(Self.option) || has(Self.command) || has(Self.fn)
    }

    var keyLabel: String {
        if keyCode == Self.noKey { return "" }
        if keyCode == Self.spaceKeyCode { return "Space" }
        if (0x21...0x7E).contains(character) { return String(UnicodeScalar(character)).uppercased() }
        return "Phím \(keyCode)" // arrows, F-keys, Return…: no printable character
    }
}
