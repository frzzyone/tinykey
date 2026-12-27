# Chrome Remote Desktop keyboard compatibility

## Source findings

TinyKey 2.1.1 installs an active Quartz tap at the head of the session event chain. The callback reads the keycode and flags, maps the produced character to the engine’s layout, and returns the original event in English mode or when the Vietnamese engine has nothing to replace. Telex `aa` passes through the first `a`, then asks to replace it with `â`. The callback posts the edits and discards the triggering key-down. [Tap registration](https://github.com/frzzyone/tinykey/blob/v2.1.1/Sources/OpenKey/macOS/ModernKey/OpenKeyManager.m#L36-L76), [callback](https://github.com/frzzyone/tinykey/blob/v2.1.1/Sources/OpenKey/macOS/ModernKey/OpenKey.mm#L403-L571), [engine dispatch](https://github.com/frzzyone/tinykey/blob/v2.1.1/Sources/OpenKey/engine/Engine.cpp#L1449-L1467).

TinyKey creates a private `CGEventSourceCreate` source and uses `CGEventCreateKeyboardEvent` for backspace, selection, padding, and text. It attaches UTF-16 with `CGEventKeyboardSetUnicodeString` and posts the pairs with `CGEventTapPostEvent`. The callback’s own-event check reads `kCGEventSourceStateID`. TinyKey 2.1.1 has no `CGEventPost` calls and does not read or write `kCGEventSourceUserData` or `kCGEventSourceUnixProcessID`. The legacy `SendKeyStepByStep` preference is cleared during first-run migration. Both output paths use the same callback proxy, so switching to per-character output would still create synthetic key events. [Event source and helpers](https://github.com/frzzyone/tinykey/blob/v2.1.1/Sources/OpenKey/macOS/ModernKey/OpenKey.mm#L66-L88), [output and callback](https://github.com/frzzyone/tinykey/blob/v2.1.1/Sources/OpenKey/macOS/ModernKey/OpenKey.mm#L197-L329), [preference reset](https://github.com/frzzyone/tinykey/blob/v2.1.1/Sources/OpenKey/macOS/ModernKey/AppDelegate.m#L91).

Chromium’s macOS injector creates Quartz events and sends them through `CGEventPost(kCGSessionEventTap)`. Its listen-only keyboard monitor also inserts at the session head. The monitor watches key-down, key-up, and modifier changes. It excludes its own PID, reports physical events (PID zero) and events from other local software, and does not look at user data. Commit `ab0cd1a251b81bc89cac0417e8c54843adc571ff` added that monitor for Chromium issue 553930843. The installed macOS host identifies itself as `157.0.8103.38`, and its shipped library contains the keyboard monitor class and source-path strings. The exact public release source and the contents of issue 594831202 could not be verified. [Keyboard event creation](https://github.com/chromium/chromium/blob/d21941c5a1a8158bbfb48bdc5e571a4afec40781/remoting/host/input_injector_mac.cc#L69-L88), [session posting](https://github.com/chromium/chromium/blob/d21941c5a1a8158bbfb48bdc5e571a4afec40781/remoting/host/input_injector_mac.cc#L165-L173), [monitor, lines 97–124](https://chromium.googlesource.com/chromium/src/+/ab0cd1a251b81bc89cac0417e8c54843adc571ff/remoting/host/input_monitor/local_keyboard_input_monitor_mac.mm#97), [commit](https://chromium.googlesource.com/chromium/src/+/ab0cd1a251b81bc89cac0417e8c54843adc571ff).

The source explains a possible sequence on the installed host. If TinyKey starts after Chrome Remote Desktop’s monitor, TinyKey’s head tap sees the second `a` first. Quartz delivers TinyKey’s replacement events to downstream taps, where Chromium’s monitor would report them as local activity. The remote-input filter releases held inputs and starts a two-second pause. The disconnect window has a separate ten-second auto-hide timer, so input can recover while the banner is still visible. Vietnamese typing worked after the tap was moved, which is consistent with this explanation. The event that triggered the banner on the installed host was not captured. [Apple tap posting](https://developer.apple.com/documentation/coregraphics/cgevent/tappostevent%28_%3A%29), [peer session](https://github.com/chromium/chromium/blob/d21941c5a1a8158bbfb48bdc5e571a4afec40781/remoting/host/peer_session_impl.cc#L923-L933), [remote input filter](https://github.com/chromium/chromium/blob/d21941c5a1a8158bbfb48bdc5e571a4afec40781/remoting/host/remote_input_filter.cc#L90-L125), [banner callbacks](https://github.com/chromium/chromium/blob/d21941c5a1a8158bbfb48bdc5e571a4afec40781/remoting/host/disconnect_window_mac.mm#L104-L170).

## Patch

Append the TinyKey tap at the session tail. Chrome Remote Desktop’s head monitor then sees the original input in either startup order. TinyKey still delivers its replacement to downstream consumers through the same Quartz callback proxy. Other session taps can now process original events before TinyKey, which makes remapper and shortcut testing relevant. Changing source metadata or switching to `CGEventPost` does not address the ordering. InputMethodKit would provide a separate composition path and require a new input source and broader app coverage. [Apple tap placement](https://developer.apple.com/documentation/coregraphics/cgeventtapplacement), [InputMethodKit](https://developer.apple.com/documentation/inputmethodkit).

## Regression checks

Run the engine and switch-key checks in [macOS_Build.md](../macOS_Build.md). The engine check verifies that `aa` still produces the same one-character replacement.

In a local GUI login, quit TinyKey and disconnect Chrome Remote Desktop before running the tap harness. Grant the terminal Accessibility and Input Monitoring if macOS requires them, then restart the terminal. From the repository root, run:

```sh
clang -fobjc-arc -framework Cocoa -framework Carbon \
  Sources/OpenKey/macOS/ModernKey/OpenKeyManager.m \
  Sources/OpenKey/macOS/EventTapCheck/main.m -o /tmp/tinykey-event-tap-check &&
/tmp/tinykey-event-tap-check
```

Both startup orders should report one original and zero replacements at the head, then zero originals and one replacement at the tail. With the old head placement, the monitor-first case should fail. A tap creation error means the test could not run in that session.

### Two-Mac session

1. On the host, quit the installed TinyKey and open the patched build. Grant Accessibility to the test build if prompted. Use the host’s ABC input source, TinyKey’s Vietnamese Telex mode, and English mode on the client. Use TextEdit with a blank document. Wait for the sharing banner to auto-hide.
2. From the client type `aa kkkkkk` without pausing, then type `Tieengs Vieetj` on a new line. Verify `â kkkkkk` and `Tiếng Việt` arrive without the banner reappearing. Switch TinyKey on the host to English and verify remote `aaaaaa`, then switch the host back to Vietnamese and verify remote `kkkkkk`. Repeat with TinyKey started before the connection and with TinyKey relaunched after the connection. If the original banner has not auto-hidden, check for an input pause immediately and repeat the banner check once it has hidden.
3. With the banner hidden, have the client repeatedly tap `k` for several seconds. While the client is still typing, press `x` once on the host’s physical keyboard and release it. The keyboard-priority check passes if `x` arrives, remote `k` input pauses briefly, and further `k` input arrives without reconnecting. Record banner visibility separately. Repeat the input-priority check with a small host mouse movement.
4. Without the remote session, verify local Telex composition, a configured macro, and the language shortcut. If you use a keyboard remapper or another input tool, repeat with it enabled.

For a separate check of synthetic host input, run the following in Terminal on the host, then focus the same TextEdit document and wait for the banner to hide. When the delayed `a` arrives, confirm that the banner reappears. This check exercises an independent source of synthetic input.

```sh
sleep 20 && osascript -e 'tell application "System Events" to key code 0'
```

### Observed results

With the patched build on the MacBook Pro host and the Mac mini sending input, the tester reported that Vietnamese typing continued without interruption. In the physical keyboard test, `x` arrived and remote `k` input paused briefly and resumed. The banner stayed hidden in that run.
