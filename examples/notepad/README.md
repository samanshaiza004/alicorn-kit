# Notepad

This is the first standalone consumer of AliKit's pilot `editor_view` package.
It keeps the document string and a bounded snapshot undo/redo history in the
example application. The component returns edits and clipboard intents; it
does not own a text buffer or file lifecycle.

The editor wraps long lines, accepts Unicode and native IME composition,
supports pointer selection and keyboard editing, reveals the focused caret,
and routes clipboard operations through Alicorn's host service.

Build it from the AliKit root with the dependencies from
`dependencies.lock.json`:

```sh
odin run examples/notepad \
  -collection:alikit=. \
  -collection:alicorn=/path/to/pinned/alicorn \
  -collection:accesskit=/path/to/pinned/odin-accesskit \
  -collection:accesskit_c=/path/to/pinned/accesskit-c/lib/platform/architecture/static
```

The TestUI suite exercises text commits, pointer drag selection, clipboard,
undo/redo, IME commit/cancel, and caret reveal in a long wrapped document.
