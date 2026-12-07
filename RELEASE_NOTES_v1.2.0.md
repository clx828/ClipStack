# ClipStack v1.2.0

## What's new

- Added All / Text / Images filters to make clipboard image history easier to browse, pin, and delete.
- Selecting a history entry now returns to the previously active app and sends `⌘V` to paste it.
- Image items are published with both PNG and TIFF representations for broader app compatibility.
- Improved paste timing by waiting for the target app to become active before sending the shortcut.

## Permissions

Automatic paste requires macOS Accessibility permission. On first selection, ClipStack requests permission and opens the relevant System Settings pane. The user must approve ClipStack there. Without approval, the item is still placed on the clipboard for manual paste.
