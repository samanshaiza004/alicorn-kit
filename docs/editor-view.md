# Editor View

`alikit:editor_view` is an interactive multiline text surface over a borrowed
`editor_model.Source_Window`. The view owns caret, selection, pointer drag,
scroll identity, and temporary IME composition state. The application owns the
document bytes, revision, clipboard policy, edit application, undo/redo, and
persistence.

This is the first E2a editor slice: it is intended for small native editors
such as a note pad or shader scratch file. It has no syntax provider, language
server, fold model, file service, or document buffer. It does not depend on
Scratchpad, Go, Caliber, Tree-sitter, or a terminal engine.

## Basic use

```odin
import ui "alicorn:ui"
import editor_model "alikit:editor_model"
import editor_view "alikit:editor_view"

App :: struct {
	text: string,
	revision: u64,
	view: editor_view.State,
}

render :: proc(app: ^App, ctx: ^ui.UI) {
	window := editor_model.Source_Window{
		window_id=1,
		revision=app.revision,
		text=app.text,
		starts_document=true,
		ends_document=true,
	}
	_ = editor_view.build(ctx, &app.view, window,
		ui.key_string("document"),
		editor_view.Options{label="Document", height=420, font_size=15, padding=12})
}
```

Call `editor_view.init` after the initial window is available, and call
`editor_view.destroy` before releasing the state. Include `handle_text_key`,
`handle_text_input`, and `after_frame` in the application's Alicorn `Program`
callbacks. An application applies each returned `Edit` synchronously before
the callback returns; `Edit.text` borrows the current input or source-window
bytes. For `.Replace`, update the document, increment its revision, and call
`document_changed` with the new source window and caret. A stale source stamp
does not produce an edit.

`examples/notepad/` is the complete native consumer. It owns its string and a
bounded 64-entry snapshot undo/redo history. It uses Alicorn's clipboard host
service and leaves all document mutations in application callbacks.

## Behavior

- Text input replaces the current selection. Horizontal movement follows the
  shared model's grapheme navigation; word movement follows its documented
  word-class runs. Shift extends selection.
- Home/End, document start/end, Up/Down, Page Up/Down, Backspace/Delete,
  word deletion, and line deletion are available from normalized text-key
  events. CRLF is treated as one navigation and deletion boundary.
- The multiline Alicorn text run wraps at the available width. Pointer hit
  testing and captured drag update the selection. Clipboard and undo/redo
  intents are returned to the application.
- IME preedit is a temporary display projection. Cancel removes the projection;
  commit returns one replacement request. The runtime's text-input target and
  after-frame caret geometry keep the platform candidate window aligned with
  the laid-out caret and reveal the caret in the scroll viewport.
- A source revision change invalidates previous coordinates until the caller
  reconciles the view with `document_changed`.

The component does not create a buffer or keep a second authoritative text
copy. This pilot is supported only when the complete editable document is
available in the supplied `Source_Window`. Although `editor_model` can map
coordinates in bounded windows, `editor_view` currently clamps selection
operations to bytes present in that window. It does not request missing bytes
or reject a copy, cut, or delete whose selection extends beyond the available
window. Do not use this pilot with asynchronously paged or bounded document
windows until that behavior is fixed.

## Validation

The pure component tests cover UTF-8 replacement, grapheme selection and
deletion, word navigation, stale revisions, IME cancel/commit, and CRLF line
deletion. Notepad's TestUI suite covers the real host callbacks for text input,
clipboard, undo/redo, and IME behavior. Build and run the native example using
the exact dependency collections from `dependencies.lock.json`:

```sh
odin test editor_view -collection:alikit=. -collection:alicorn=/path/to/pinned/alicorn <AccessKit compiler arguments>
odin test examples/notepad -collection:alikit=. -collection:alicorn=/path/to/pinned/alicorn <AccessKit compiler arguments>
odin run examples/notepad -collection:alikit=. -collection:alicorn=/path/to/pinned/alicorn <AccessKit compiler arguments>
```

The Odin text shaper and Alicorn TestUI are tested locally. Native IME
candidate-window placement, screen-reader output, GPU rendering, DPI changes,
and physical keyboard behavior still require desktop validation.
