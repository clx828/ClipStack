# ClipStack v1.3.2

## Fixes

- Store direct image URLs as image references and render previews in the history list.
- Keep bitmap clipboard entries unchanged; image URL previews use an ephemeral request without shared cookies and a bounded response size.
- Selecting an image URL copies its address to the pasteboard.
