# ClipStack v1.2.2

## Fixes

- Track the most recently active external app as a fallback target when the status-bar panel is opened.
- Wait for that app to activate, then post the paste shortcut directly to its process instead of broadcasting to the current frontmost app.
- Retain the Accessibility permission check required by macOS for synthetic keyboard events.

## Permissions

Automatic paste requires macOS Accessibility permission. Approve ClipStack in the Accessibility pane when prompted.
