# Repository Guidelines

## Project Structure & Module Organization

ClipStack is a native macOS menu-bar app written in Swift/AppKit, built directly with `swiftc` (there is no Xcode project or package manifest).

- `Sources/` contains app startup, clipboard monitoring/storage, persistence, hot-key handling, and panel UI.
- `Resources/` holds app resources such as `AppIcon.icns`.
- `Scripts/make_icon.swift` generates the icon artwork and iconset.
- `Info.plist` defines the app bundle metadata; `build.sh` assembles `build/ClipStack.app`.
- `build/` contains generated app bundles and archives; do not treat these as source files.

## Build, Test, and Development Commands

- `./build.sh` compiles all `Sources/*.swift`, packages the app, and applies ad-hoc signing. Requires macOS 13+ and Xcode Command Line Tools.
- `open build/ClipStack.app` launches the locally built app.
- `swift Scripts/make_icon.swift /tmp/ClipStack.iconset` regenerates iconset images; use `iconutil -c icns /tmp/ClipStack.iconset -o Resources/AppIcon.icns` to package them.

There is no automated test suite currently. For behavior changes, build and manually verify clipboard capture, search, pin/delete, persistence across restart, and the `⌥V` panel shortcut.

## Coding Style & Naming Conventions

Use four-space indentation and the existing Swift conventions: `UpperCamelCase` for types and `lowerCamelCase` for methods, properties, and locals. Keep files focused by responsibility, prefer AppKit/Foundation APIs already used in the project, and add brief comments for non-obvious behavior. Avoid introducing dependencies or an Xcode project without a clear need.

## Testing Guidelines

No test target or coverage threshold is configured. Keep changes small and validate with `./build.sh`; include manual reproduction and verification steps in the pull request. If adding tests, document how to run them and keep test names descriptive of the expected behavior.

## Commit & Pull Request Guidelines

Recent commits use short, descriptive subjects, often in Chinese, with an optional version or feature prefix (for example, `v1.1：剪贴板历史持久化到本地`). Follow that concise style and keep each commit focused. Pull requests should explain the user-visible change, list validation performed, link related issues when available, and include screenshots for UI changes.

## Security & Configuration Tips

Clipboard history is stored locally as plaintext JSON and PNG files under `~/Library/Application Support/ClipStack/`. Do not include real clipboard content, credentials, or personal data in examples, logs, or test fixtures.
