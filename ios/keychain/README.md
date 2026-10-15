# iOS device id (Keychain) - what's here and what's left

## Why this exists
`identifierForVendor` (what `OS.get_unique_id()` returns on iOS) can
change after an uninstall + reinstall if this is the only app on the
device from your vendor id. That's not safe enough for tying a
returning player back to their purchases in the payment flow. The
`GameData._get_device_id()` (in `scripts/GameData.gd`) already looks
for a native singleton called `TCDeviceId` first and only falls back
to `identifierForVendor` if that singleton isn't present:

```gdscript
if Engine.has_singleton("TCDeviceId"):
    var plugin = Engine.get_singleton("TCDeviceId")
    var keychain_id = plugin.get_device_id()
```

## What's done
`TCDeviceIdKeychain.swift` in this folder is the actual Keychain
read/write logic: get-or-create a UUID in the Keychain, which is NOT
wiped on uninstall (only a full device erase clears it). This part is
plain iOS `Security` framework code and is safe to use as-is.

## What's left (needs a Mac + Xcode, can't be done from here)
That Swift file needs to be wrapped as a small Godot **iOS plugin**
that:
1. Registers a singleton named exactly `TCDeviceId`.
2. Exposes one method, `get_device_id() -> String`, that calls
   `TCDeviceIdKeychain.getOrCreateId()`.
3. Gets built into an `.xcframework` and referenced by a `.gdip` file
   under `res://ios/plugins/`, per Godot's iOS plugin export docs.

Because this depends on your exact Godot 4.7 toolchain/Xcode version
(the packaging format has changed across Godot 4.x releases), follow
the current official steps here rather than a guess baked into this
repo:
https://docs.godotengine.org/en/stable/tutorials/platform/ios/index.html
(the "Godot iOS plugin" section).

## Until the plugin is built
The game runs fine without it - `_get_device_id()` just uses
`identifierForVendor` in the meantime, so nothing is blocked. Build
and drop in the plugin before you turn on real payments, since that's
the part this whole thing is protecting.
