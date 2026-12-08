# ClipStack v1.2.1

## Fixes

- Declare PNG and TIFF pasteboard types before writing image bytes, improving compatibility with apps that paste bitmap content.
- Clip the panel's visual effect inside a rounded host and remove the rectangular window shadow/outline artifact.

## Permissions

Automatic paste still requires macOS Accessibility permission. The app requests it and opens the relevant System Settings pane; the user must approve it there.
