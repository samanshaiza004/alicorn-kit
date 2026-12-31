# Editor Model

`alikit:editor_model` is a pure, allocation-free source-coordinate helper for
applications that render an editor-like view. It stores only scalar caret and
selection coordinates. Source bytes, display bytes, and span arrays remain
caller-owned and borrowed for each call. The package has no UI, runtime,
parser, or text-buffer dependency.

## Coordinates and borrowed windows

`Source_Window` describes one available byte slice of a logical source:

```odin
window := editor_model.Source_Window{
	window_id=source_id,
	revision=source_revision,
	base_offset=first_byte_offset,
	text=source_bytes,
	starts_document=has_document_start,
	ends_document=has_document_end,
}
```

All positions are absolute UTF-8 **byte offsets**. `base_offset` is the
absolute offset represented by `text[0]`. Use the same nonzero `window_id` for
different slices of one logical source, and increment `revision` whenever its
bytes change. A borrowed window should begin and end on UTF-8 scalar
boundaries. `starts_document` and `ends_document` say whether the window edges
are actual document edges; they let navigation distinguish a real boundary
from a page or long-line cut. A window boundary must not split a CRLF pair;
keep both bytes together when slicing a document, just as you keep UTF-8
scalars together.

Caret positions and all mappings remain UTF-8 byte offsets. Left and Right
move by one extended grapheme cluster using Odin's `core:unicode/utf8`
iterator, including combining sequences, emoji modifiers, ZWJ sequences, and
regional-indicator pairs. Malformed byte sequences remain individual steps.
The model rejects a caret between CR and LF. Byte offsets and display mappings
can still address offsets inside encoded scalars; caret state accepts scalar
boundaries, while navigation snaps to grapheme boundaries.

## Source and display mapping

`Display_Map` borrows a display string and an ordered `[]Display_Span`. Call
`bind_display` to stamp and validate it against the exact source window. The
display spans must cover the display string contiguously from byte zero.

- A `.Source` span maps equal-length source and display byte ranges. The bytes
  must match exactly.
- A `.Synthetic` span maps display-only bytes to its explicit absolute source
  `anchor`.
- Source spans and anchors must move forward through the source. Gaps are
allowed; source bytes omitted from the display return `.Unmapped`.

`source_to_display` and `display_to_source` take an `Affinity` at seams.
`.Before` chooses the preceding display/source anchor, and `.After` chooses the
following one. Inside a synthetic span, display positions map to that span's
anchor. A map is `.Stale_Map` if the source identity, revision, base offset, or
window length no longer matches. If the caller edits bytes in place, it must
advance the revision before reusing maps or state.

```odin
display_spans := [3]editor_model.Display_Span{
	{kind=.Source, display_start=0, display_end=3, source_start=40, source_end=43},
	{kind=.Synthetic, display_start=3, display_end=5, anchor=43},
	{kind=.Source, display_start=5, display_end=8, source_start=43, source_end=46},
}
mapping, status := editor_model.bind_display(window, "abc<>def", display_spans[:])
display_byte, status := editor_model.source_to_display(window, mapping, 43, .After)
```

Direct spans must contain identical bytes. The example's first source span
therefore requires `window.text[0:3] == "abc"`, and the last requires
`window.text[3:6] == "def"` when `base_offset` is 40. The synthetic bytes `<>`
are explicitly anchored to absolute source offset 43.

## Selection and navigation

`new_state` creates a caret with its source identity and revision stamp.
`set_caret` sets a source coordinate and optionally extends from the existing
anchor. `selection_range` returns a normalized half-open byte range and says
whether it is active. `move` supports Left, Right, Word_Left, Word_Right, Up,
Down, Home, and End.

Left and Right move by one grapheme cluster. Word_Left and Word_Right follow
Scratchpad's word-class runs: whitespace is skipped, punctuation is its own
class, and Han, Hiragana, Katakana, and ordinary letter/digit/mark/underscore
runs have distinct boundaries. A class boundary inside a grapheme snaps to
the grapheme edge. Up and Down preserve the preferred **byte** column and
clamp it to the target line. Home and End stop before line-ending bytes.
Without extension, horizontal and word movement collapse a selection to the
corresponding edge; with extension, the anchor stays fixed.

When Home or End reaches a visible edge of an incomplete line, it moves to
that edge and returns `.Window_Edge`. Horizontal and word movement return
`.Window_Edge` without crossing an incomplete grapheme or word run. Vertical
movement returns `.Window_Edge` without inventing unavailable source bytes.
Navigation at a known document edge returns `.Document_Edge`. A state from
another source or revision returns `.Stale_State`; a caret outside the current
borrowed window returns `.Out_Of_Window`.

```odin
state, status := editor_model.new_state(window, initial_source_byte)
if status == .Ok {
	status = editor_model.move(&state, window, .Right, extend_selection)
	range := editor_model.selection_range(state)
}
```

## Parity boundary and next gate

This E1 package supplies source/display coordinate mapping, byte-based
selection, grapheme and word-class navigation, and basic line navigation over
bounded windows. It does not yet match Scratchpad's complete editor behavior.
Subword and page navigation, editing, IME, clipboard, wrapping, folds, and view
rendering are outside this model. The word classes intentionally follow the
current Scratchpad contract and are not a full Unicode word-break or language
segmentation implementation.

## Validation

The package tests are focused and pure:

```sh
odin test editor_model -define:ODIN_TEST_THREADS=1
```

Run the required AliKit suite with `./tools/test.ps1 -Odin odin` on a host with
PowerShell and the pinned Alicorn checkout available. This model does not
provide editing operations, owned storage, layout, syntax parsing, or
interactive presentation.
