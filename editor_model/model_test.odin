package editor_model

import "core:testing"

@(test)
test_utf8_coordinates_and_crlf_horizontal_steps :: proc(t: ^testing.T) {
	window := Source_Window{
		window_id=7,
		revision=3,
		base_offset=100,
		text="Aé😀\r\nz",
		starts_document=true,
		ends_document=true,
	}
	state, status := new_state(window, 100)
	testing.expect(t, status == .Ok, "state should initialize at the first byte boundary")
	status = move(&state, window, .Right)
	testing.expect(t, status == .Ok && state.caret == 101, "ASCII advances one source byte")
	status = move(&state, window, .Right)
	testing.expect(t, status == .Ok && state.caret == 103, "a two-byte UTF-8 scalar advances by its byte width")
	status = move(&state, window, .Right)
	testing.expect(t, status == .Ok && state.caret == 107, "a four-byte UTF-8 scalar advances by its byte width")
	status = move(&state, window, .Right)
	testing.expect(t, status == .Ok && state.caret == 109, "CRLF is one horizontal navigation step")
	status = move(&state, window, .Left)
	testing.expect(t, status == .Ok && state.caret == 107, "moving left crosses the full CRLF pair")

	_, status = new_state(window, 102)
	testing.expect(t, status == .Invalid_Caret_Boundary, "caret positions inside a UTF-8 scalar are rejected")
	_, status = new_state(window, 108)
	testing.expect(t, status == .Invalid_Caret_Boundary, "caret positions between CR and LF are rejected")
}

@(test)
test_display_map_uses_explicit_synthetic_anchors_and_affinity :: proc(t: ^testing.T) {
	window := Source_Window{
		window_id=12,
		revision=5,
		base_offset=40,
		text="abcd",
		starts_document=true,
		ends_document=true,
	}
	spans := [4]Display_Span{
		{kind=.Source, display_start=0, display_end=1, source_start=40, source_end=41},
		{kind=.Synthetic, display_start=1, display_end=2, anchor=41},
		{kind=.Synthetic, display_start=2, display_end=3, anchor=42},
		{kind=.Source, display_start=3, display_end=5, source_start=42, source_end=44},
	}
	mapping, status := bind_display(window, "aXYcd", spans[:])
	testing.expect(t, status == .Ok, "a complete monotone map with explicit anchors should validate")
	display: int
	display, status = source_to_display(window, mapping, 41, .Before)
	testing.expect(t, status == .Ok && display == 1, "Before chooses the leading edge of anchored synthetic text")
	display, status = source_to_display(window, mapping, 41, .After)
	testing.expect(t, status == .Ok && display == 2, "After chooses the trailing edge of synthetic text")
	source: int
	source, status = display_to_source(window, mapping, 2, .Before)
	testing.expect(t, status == .Ok && source == 41, "Before chooses the preceding synthetic anchor at a display seam")
	source, status = display_to_source(window, mapping, 2, .After)
	testing.expect(t, status == .Ok && source == 42, "After chooses the following synthetic anchor at a display seam")
	display, status = source_to_display(window, mapping, 43)
	testing.expect(t, status == .Ok && display == 4, "direct source bytes map by byte offset")
	source, status = display_to_source(window, mapping, 4)
	testing.expect(t, status == .Ok && source == 43, "direct display bytes map back by byte offset")
	_, status = source_to_display(window, mapping, 45)
	testing.expect(t, status == .Out_Of_Window, "source positions outside the borrowed window are rejected")
	_, status = display_to_source(window, mapping, 6)
	testing.expect(t, status == .Invalid_Offset, "display positions outside the borrowed string are rejected")
	_, status = display_to_source(window, mapping, 2, Affinity(99))
	testing.expect(t, status == .Invalid_Affinity, "unknown seam affinity values are rejected")

	changed := window
	changed.revision += 1
	_, status = display_to_source(changed, mapping, 2)
	testing.expect(t, status == .Stale_Map, "a map cannot be reused after the source revision changes")
}

@(test)
test_omitted_source_bytes_report_unmapped :: proc(t: ^testing.T) {
	window := Source_Window{window_id=15, revision=2, text="abcdef", starts_document=true, ends_document=true}
	spans := [3]Display_Span{
		{kind=.Source, display_start=0, display_end=1, source_start=0, source_end=1},
		{kind=.Synthetic, display_start=1, display_end=2, anchor=1},
		{kind=.Source, display_start=2, display_end=3, source_start=5, source_end=6},
	}
	mapping, status := bind_display(window, "aXf", spans[:])
	_, status = source_to_display(window, mapping, 3)
	testing.expect(t, status == .Unmapped, "a source byte omitted between mapped spans has no display position")
}

@(test)
test_direct_display_mapping_preserves_utf8_byte_coordinates :: proc(t: ^testing.T) {
	window := Source_Window{
		window_id=19,
		revision=1,
		base_offset=500,
		text="Aé😀\r\nz",
		starts_document=true,
		ends_document=true,
	}
	spans := [1]Display_Span{{
		kind=.Source,
		display_start=0,
		display_end=len(window.text),
		source_start=window.base_offset,
		source_end=window.base_offset+len(window.text),
	}}
	mapping, status := bind_display(window, window.text, spans[:])
	display, map_status := source_to_display(window, mapping, 505)
	source, reverse_status := display_to_source(window, mapping, 5)
	testing.expect(t, status == .Ok && map_status == .Ok && display == 5,
		"source and display coordinates count UTF-8 bytes, not Unicode scalars")
	testing.expect(t, reverse_status == .Ok && source == 505,
		"direct display mapping returns the same absolute source byte offset")
}

@(test)
test_vertical_navigation_preserves_byte_column_across_short_lines :: proc(t: ^testing.T) {
	window := Source_Window{
		window_id=23,
		revision=1,
		base_offset=0,
		text="alpha\r\nx\nlong",
		starts_document=true,
		ends_document=true,
	}
	state, status := new_state(window, 3)
	status = move(&state, window, .Down)
	testing.expect(t, status == .Ok && state.caret == 8,
		"Down clamps to the short line end while retaining the byte column")
	status = move(&state, window, .Down)
	testing.expect(t, status == .Ok && state.caret == 12,
		"a second Down returns to the preferred byte column on the longer line")
	status = move(&state, window, .Up)
	testing.expect(t, status == .Ok && state.caret == 8,
		"Up keeps the preferred byte column while clamping the short line")
	status = move(&state, window, .Up)
	testing.expect(t, status == .Ok && state.caret == 3,
		"the preserved byte column is restored on the first line")
	status = move(&state, window, .End)
	testing.expect(t, status == .Ok && state.caret == 5, "End stops before the CRLF bytes")
	status = move(&state, window, .Right)
	testing.expect(t, status == .Ok && state.caret == 7, "Right moves from before CRLF to the next line start")
}

@(test)
test_selection_extension_and_collapse :: proc(t: ^testing.T) {
	window := Source_Window{window_id=31, revision=2, text="abcdef", starts_document=true, ends_document=true}
	state, status := new_state(window, 2)
	status = move(&state, window, .Right, true)
	testing.expect(t, status == .Ok && state.anchor == 2 && state.caret == 3,
		"extended navigation keeps the selection anchor fixed")
	range := selection_range(state)
	testing.expect(t, range.active && range.start == 2 && range.end == 3,
		"selection range is normalized independently of its active end")
	status = move(&state, window, .Left)
	testing.expect(t, status == .Ok && state.anchor == 2 && state.caret == 2,
		"non-extended horizontal navigation collapses a selection to its left edge")
}

@(test)
test_state_survives_rewindowing_within_one_source_revision :: proc(t: ^testing.T) {
	whole := Source_Window{
		window_id=37,
		revision=6,
		base_offset=0,
		text="abcdef",
		starts_document=true,
		ends_document=true,
	}
	state, status := new_state(whole, 1)
	status = set_caret(&state, whole, 3, true)
	page := Source_Window{
		window_id=whole.window_id,
		revision=whole.revision,
		base_offset=2,
		text="cdef",
		starts_document=false,
		ends_document=true,
	}
	status = move(&state, page, .Right, true)
	range := selection_range(state)
	testing.expect(t, status == .Ok && state.caret == 4 && range.start == 1 && range.end == 4,
		"a same-revision page can continue a selection whose anchor is outside the current window")
}

@(test)
test_window_edges_and_long_line_navigation :: proc(t: ^testing.T) {
	line: [4096]u8
	for i in 0..<len(line) { line[i] = 'x' }
	window := Source_Window{
		window_id=41,
		revision=8,
		base_offset=200,
		text=string(line[:]),
		starts_document=false,
		ends_document=false,
	}
	state, status := new_state(window, 200+2048)
	status = move(&state, window, .Home)
	testing.expect(t, status == .Window_Edge && state.caret == 200,
		"Home reaches the visible start of a long partial line and reports the window edge")
	status = move(&state, window, .End)
	testing.expect(t, status == .Window_Edge && state.caret == 200+len(line),
		"End reaches the visible end of a long partial line and reports the window edge")
	status = move(&state, window, .Right)
	testing.expect(t, status == .Window_Edge, "Right does not invent bytes beyond a partial window")
	status = move(&state, window, .Left)
	testing.expect(t, status == .Ok && state.caret == 200+len(line)-1,
		"Left remains usable at the visible end of a long line")
	status = set_caret(&state, window, 200)
	status = move(&state, window, .Left)
	testing.expect(t, status == .Window_Edge && state.caret == 200,
		"Left reports the unknown preceding source at the window start")
}

@(test)
test_down_from_an_incomplete_line_requires_a_preferred_column :: proc(t: ^testing.T) {
	window := Source_Window{
		window_id=47,
		revision=3,
		base_offset=800,
		text="abcdefghij\nnext line",
		starts_document=false,
		ends_document=true,
	}
	state, status := new_state(window, 810)
	status = move(&state, window, .Down)
	testing.expect(t, status == .Window_Edge && state.caret == 810,
		"Down must not treat a clipped line start as logical column zero or move the caret with an invented column")
}

@(test)
test_invalid_map_and_stale_state_are_rejected :: proc(t: ^testing.T) {
	window := Source_Window{window_id=51, revision=4, base_offset=10, text="abc", starts_document=true, ends_document=true}
	bad_spans := [1]Display_Span{{kind=.Source, display_start=1, display_end=3, source_start=10, source_end=12}}
	_, status := bind_display(window, "ab", bad_spans[:])
	testing.expect(t, status == .Invalid_Map, "display maps must start at zero and cover their bytes contiguously")
	wrong_bytes := [1]Display_Span{{kind=.Source, display_start=0, display_end=3, source_start=10, source_end=13}}
	_, status = bind_display(window, "xyz", wrong_bytes[:])
	testing.expect(t, status == .Invalid_Map, "direct spans must contain the source bytes they claim to map")
	state: State
	state, status = new_state(window, 11)
	changed := window
	changed.revision += 1
	status = move(&state, changed, .Right)
	testing.expect(t, status == .Stale_State && state.caret == 11,
		"navigation rejects state from an earlier source revision without moving it")
	other_source := window
	other_source.window_id += 1
	status = move(&state, other_source, .Right)
	testing.expect(t, status == .Stale_State, "navigation rejects state from another source identity")
	invalid := window
	invalid.window_id = 0
	_, status = new_state(invalid, 10)
	testing.expect(t, status == .Invalid_Window, "zero source identity is invalid")
}
