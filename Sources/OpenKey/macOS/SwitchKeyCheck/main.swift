// Run from Sources/OpenKey/macOS: swiftc ModernKey/SwitchKey.swift SwitchKeyCheck/main.swift -o /tmp/skc && /tmp/skc

// Value actually saved on this Mac (⌃ + 🌐, no key), sign-extended by NSUserDefaults.
var k = SwitchKey(defaultsValue: -33549826)
assert(k.raw == 0xFE0011FE)
assert(k.has(SwitchKey.control) && k.has(SwitchKey.fn) && !k.has(SwitchKey.shift))
assert(k.keyCode == SwitchKey.noKey && k.keyLabel == "")
assert(k.defaultsValue == -33549826, "must round-trip to the same NSInteger the ObjC side writes")

k.set(SwitchKey.control, false)
assert(k.raw == 0xFE0010FE && !k.has(SwitchKey.control) && k.has(SwitchKey.fn))

// App default: ⌥ + z
var d = SwitchKey(defaultsValue: 0x7A000206)
assert(d.has(SwitchKey.option) && d.keyCode == 6 && d.keyLabel == "Z")

// Setting a key keeps the modifiers untouched.
d.set(SwitchKey.shift, true)
d.setKey(code: SwitchKey.spaceKeyCode, character: 32)
assert(d.has(SwitchKey.option) && d.has(SwitchKey.shift) && d.keyCode == 49 && d.keyLabel == "Space")
assert(d.raw == 0x2000_0A31)

// Non-printable keys (F5: keyCode 96, UTF-8 lead byte 0xEF) get a readable label.
var f = d
f.setKey(code: 96, character: 0xEF)
assert(f.keyLabel == "Phím 96")

// A key without ⌃/⌥/⌘/🌐 would eat that letter; modifier-only combos are fine.
var bare = SwitchKey(defaultsValue: 0x7A000206)   // ⌥Z
assert(bare.isUsable)
bare.set(SwitchKey.option, false)
assert(!bare.isUsable)
bare.set(SwitchKey.shift, true)
assert(!bare.isUsable)
assert(SwitchKey(defaultsValue: -33550082).isUsable) // 🌐 only, no key

print("SwitchKey OK")
