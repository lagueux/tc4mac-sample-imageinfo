# Changelog

## Unreleased

### Changed

- `make-plugin.sh` builds `ImageInfo.tc4mplugin` (was `ImageInfo.tcplugin`),
  the macOS plugin bundle extension since lagueux/tc4mac#572. The icon is
  now `tc4mplugin.icns`. tc4mac no longer loads or installs a `.tcplugin`.
- Built against tc4mac-plugin-sdk 3.0.0 (`from: "3.0.0"`).
- `main.swift` runs the SDK's `PluginServer` instead of its own framing
  loop and request switch. Requests are now served concurrently, and a host
  `cancel` cancels the request it names.
- `value(of:forFileAt:)` stops before reading the file when its request was
  cancelled.

Unchanged: the plugin id, display name, fields, values and manifest. The
wire protocol is the same as with SDK 2.0.0.

### Added

- Tests that drive the plugin through `PluginServer` over pipes (`hello`,
  `content.fields`, `content.value`, an unsupported method) and a
  cancellation test.

## 1.0.0

- The image properties content sample, built against tc4mac-plugin-sdk 2.0.0.
