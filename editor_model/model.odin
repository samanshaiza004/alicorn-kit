package editor_model

import unicode "core:unicode"
import unicode_utf8 "core:unicode/utf8"

// A borrowed source window. Coordinates are absolute UTF-8 byte offsets in
// the logical source. `window_id` identifies that source; `revision` changes
// whenever its bytes change. Windows from one source revision may be repaged
// by changing `base_offset` and `text`.
Source_Window :: struct {
	window_id:      u64,
	revision:       u64,
	base_offset:    int,
	text:            string,
	starts_document: bool,
	ends_document:   bool,
}

Span_Kind :: enum {
	Source,
	Synthetic,
}

// Display_Span maps one half-open display byte range. Source spans map equal
// length byte ranges. Synthetic spans have no source bytes and must name the
// absolute source byte offset they are anchored to.
Display_Span :: struct {
	kind:          Span_Kind,
	display_start: int,
	display_end:   int,
	source_start:  int,
	source_end:    int,
	anchor:        int,
}

// Display_Map borrows both display_text and spans. Its source stamp binds it
// to exactly one borrowed source window at one revision.
Display_Map :: struct {
	source_id:     u64,
	revision:      u64,
	source_base:   int,
	source_length: int,
	display_text:  string,
	spans:         []Display_Span,
}

Affinity :: enum {
	Before,
	After,
}

Status :: enum {
	Ok,
	Invalid_Window,
	Invalid_Map,
	Stale_Map,
	Stale_State,
	Out_Of_Window,
	Invalid_Offset,
	Invalid_Caret_Boundary,
	Invalid_Affinity,
	Unmapped,
	Window_Edge,
	Document_Edge,
}

Key :: enum {
	Left,
	Right,
	Word_Left,
	Word_Right,
	Up,
	Down,
	Home,
	End,
}

@(private)
word_class :: enum { Space, Punctuation, Word, Han, Hiragana, Katakana }

// State stores only source coordinates and the source stamp. It owns no text.
// The anchor stays fixed while extending a selection; caret is the active end.
State :: struct {
	window_id:           u64,
	revision:            u64,
	anchor:              int,
	caret:               int,
	preferred_byte_column: int,
	has_preferred_column: bool,
}

Selection_Range :: struct {
	start: int,
	end:   int,
	active: bool,
}

validate_window :: proc(window: Source_Window) -> Status {
	if window.window_id == 0 || window.base_offset < 0 { return .Invalid_Window }
	if len(window.text) > 0 && window.base_offset+len(window.text) < window.base_offset {
		return .Invalid_Window
	}
	return .Ok
}

@(private)
window_end :: proc(window: Source_Window) -> int {
	return window.base_offset + len(window.text)
}

@(private)
window_local_offset :: proc(window: Source_Window, absolute: int) -> (local: int, ok: bool) {
	if absolute < window.base_offset { return 0, false }
	local = absolute - window.base_offset
	return local, local <= len(window.text)
}

// bind_display creates a borrowed display map and validates its span table.
bind_display :: proc(
	window: Source_Window,
	display_text: string,
	spans: []Display_Span,
) -> (mapping: Display_Map, status: Status) {
	if validate_window(window) != .Ok { return {}, .Invalid_Window }
	mapping = Display_Map{
		source_id=window.window_id,
		revision=window.revision,
		source_base=window.base_offset,
		source_length=len(window.text),
		display_text=display_text,
		spans=spans,
	}
	status = validate_map(window, mapping)
	if status != .Ok { return {}, status }
	return mapping, .Ok
}

validate_map :: proc(window: Source_Window, mapping: Display_Map) -> Status {
	if validate_window(window) != .Ok { return .Invalid_Window }
	if mapping.source_id != window.window_id || mapping.revision != window.revision ||
		mapping.source_base != window.base_offset || mapping.source_length != len(window.text) {
		return .Stale_Map
	}
	display_cursor := 0
	last_source_position := window.base_offset
	has_source_position := false
	for span in mapping.spans {
		if span.display_start != display_cursor || span.display_end <= span.display_start ||
			span.display_end > len(mapping.display_text) {
			return .Invalid_Map
		}
		switch span.kind {
		case .Source:
			if span.source_start < window.base_offset || span.source_end < span.source_start ||
				span.source_end > window_end(window) ||
				span.source_end-span.source_start != span.display_end-span.display_start {
				return .Invalid_Map
			}
			if has_source_position && span.source_start < last_source_position { return .Invalid_Map }
			source_local_start := span.source_start-window.base_offset
			source_local_end := span.source_end-window.base_offset
			if window.text[source_local_start:source_local_end] != mapping.display_text[span.display_start:span.display_end] {
				return .Invalid_Map
			}
			last_source_position = span.source_end
			has_source_position = true
		case .Synthetic:
			if span.anchor < window.base_offset || span.anchor > window_end(window) { return .Invalid_Map }
			if has_source_position && span.anchor < last_source_position { return .Invalid_Map }
			last_source_position = span.anchor
			has_source_position = true
		case:
			return .Invalid_Map
		}
		display_cursor = span.display_end
	}
	if display_cursor != len(mapping.display_text) { return .Invalid_Map }
	return .Ok
}

// source_to_display maps a source byte offset into the display. Synthetic
// spans anchored at that offset are resolved to their leading or trailing edge
// according to affinity. Source bytes omitted from display have no mapping.
source_to_display :: proc(
	window: Source_Window,
	mapping: Display_Map,
	absolute: int,
	affinity: Affinity = .After,
) -> (display_offset: int, status: Status) {
	if status = validate_map(window, mapping); status != .Ok { return 0, status }
	if affinity != .Before && affinity != .After { return 0, .Invalid_Affinity }
	if _, ok := window_local_offset(window, absolute); !ok { return 0, .Out_Of_Window }
	first_synthetic := -1
	last_synthetic := -1
	for span, index in mapping.spans {
		if span.kind == .Synthetic && span.anchor == absolute {
			if first_synthetic < 0 { first_synthetic = index }
			last_synthetic = index
		}
	}
	if first_synthetic >= 0 {
		if affinity == .Before { return mapping.spans[first_synthetic].display_start, .Ok }
		return mapping.spans[last_synthetic].display_end, .Ok
	}
	for span in mapping.spans {
		if span.kind == .Source && absolute >= span.source_start && absolute <= span.source_end {
			return span.display_start + absolute-span.source_start, .Ok
		}
	}
	if len(mapping.spans) == 0 && len(window.text) == 0 && absolute == window.base_offset {
		return 0, .Ok
	}
	return 0, .Unmapped
}

// display_to_source maps a display byte offset to a source byte offset. Bytes
// within synthetic text map to its explicit anchor. Affinity chooses the
// adjacent span at a shared display boundary.
display_to_source :: proc(
	window: Source_Window,
	mapping: Display_Map,
	display_offset: int,
	affinity: Affinity = .After,
) -> (absolute: int, status: Status) {
	if status = validate_map(window, mapping); status != .Ok { return 0, status }
	if affinity != .Before && affinity != .After { return 0, .Invalid_Affinity }
	if display_offset < 0 || display_offset > len(mapping.display_text) { return 0, .Invalid_Offset }
	if len(mapping.spans) == 0 && len(window.text) == 0 && display_offset == 0 {
		return window.base_offset, .Ok
	}
	if len(mapping.spans) == 0 && display_offset == 0 { return 0, .Unmapped }
	if display_offset > 0 && display_offset < len(mapping.display_text) {
		for span in mapping.spans {
			if display_offset > span.display_start && display_offset < span.display_end {
				if span.kind == .Synthetic { return span.anchor, .Ok }
				return span.source_start + display_offset-span.display_start, .Ok
			}
		}
	}
	if affinity == .Before {
		for index := len(mapping.spans)-1; index >= 0; index -= 1 {
			span := mapping.spans[index]
			if span.display_end == display_offset {
				if span.kind == .Synthetic { return span.anchor, .Ok }
				return span.source_end, .Ok
			}
		}
	}
	for span in mapping.spans {
		if span.display_start == display_offset {
			if span.kind == .Synthetic { return span.anchor, .Ok }
			return span.source_start, .Ok
		}
	}
	if display_offset == len(mapping.display_text) {
		span := mapping.spans[len(mapping.spans)-1]
		if span.kind == .Synthetic { return span.anchor, .Ok }
		return span.source_end, .Ok
	}
	return 0, .Invalid_Offset
}

@(private)
utf8_width_at :: proc(text: string, index: int) -> int {
	if index < 0 || index >= len(text) { return 0 }
	a := text[index]
	if a < 0x80 { return 1 }
	if a >= 0xc2 && a <= 0xdf && index+1 < len(text) {
		b := text[index+1]
		if b >= 0x80 && b <= 0xbf { return 2 }
	}
	if index+2 < len(text) {
		b, c := text[index+1], text[index+2]
		if b >= 0x80 && b <= 0xbf && c >= 0x80 && c <= 0xbf {
			if a == 0xe0 && b >= 0xa0 && b <= 0xbf { return 3 }
			if a >= 0xe1 && a <= 0xec { return 3 }
			if a == 0xed && b >= 0x80 && b <= 0x9f { return 3 }
			if a >= 0xee && a <= 0xef { return 3 }
		}
	}
	if index+3 < len(text) {
		b, c, d := text[index+1], text[index+2], text[index+3]
		if c >= 0x80 && c <= 0xbf && d >= 0x80 && d <= 0xbf {
			if a == 0xf0 && b >= 0x90 && b <= 0xbf { return 4 }
			if a >= 0xf1 && a <= 0xf3 && b >= 0x80 && b <= 0xbf { return 4 }
			if a == 0xf4 && b >= 0x80 && b <= 0x8f { return 4 }
		}
	}
	return 1
}

@(private)
is_caret_boundary :: proc(window: Source_Window, local: int) -> bool {
	if local < 0 || local > len(window.text) { return false }
	if local > 0 && local < len(window.text) && window.text[local-1] == '\r' && window.text[local] == '\n' {
		return false
	}
	start := max(0, local-3)
	for candidate in start..<local {
		width := utf8_width_at(window.text, candidate)
		if width > 1 && candidate+width > local { return false }
	}
	return true
}

new_state :: proc(window: Source_Window, caret: int) -> (state: State, status: Status) {
	if status = validate_window(window); status != .Ok { return {}, status }
	if _, ok := window_local_offset(window, caret); !ok { return {}, .Out_Of_Window }
	local := caret-window.base_offset
	if !is_caret_boundary(window, local) { return {}, .Invalid_Caret_Boundary }
	return State{
		window_id=window.window_id,
		revision=window.revision,
		anchor=caret,
		caret=caret,
	}, .Ok
}

@(private)
validate_state :: proc(state: ^State, window: Source_Window) -> Status {
	if state == nil { return .Stale_State }
	if validate_window(window) != .Ok { return .Invalid_Window }
	if state.window_id != window.window_id || state.revision != window.revision { return .Stale_State }
	local, ok := window_local_offset(window, state.caret)
	if !ok { return .Out_Of_Window }
	if !is_caret_boundary(window, local) { return .Invalid_Caret_Boundary }
	return .Ok
}

selection_range :: proc(state: State) -> Selection_Range {
	if state.anchor == state.caret { return Selection_Range{start=state.caret, end=state.caret} }
	if state.anchor < state.caret {
		return Selection_Range{start=state.anchor, end=state.caret, active=true}
	}
	return Selection_Range{start=state.caret, end=state.anchor, active=true}
}

set_caret :: proc(state: ^State, window: Source_Window, caret: int, extend := false) -> Status {
	if status := validate_state(state, window); status != .Ok { return status }
	local, ok := window_local_offset(window, caret)
	if !ok { return .Out_Of_Window }
	if !is_caret_boundary(window, local) { return .Invalid_Caret_Boundary }
	state.caret = caret
	if !extend { state.anchor = caret }
	state.has_preferred_column = false
	return .Ok
}

@(private)
newline_width_at :: proc(text: string, index: int) -> int {
	if index < 0 || index >= len(text) { return 0 }
	if text[index] == '\r' {
		if index+1 < len(text) && text[index+1] == '\n' { return 2 }
		return 1
	}
	if text[index] == '\n' { return 1 }
	return 0
}

@(private)
line_bounds :: proc(window: Source_Window, local: int) -> (
	start: int,
	end: int,
	start_known: bool,
	end_known: bool,
) {
	start = 0
	start_known = window.starts_document
	index := 0
	for index < local {
		newline_width := newline_width_at(window.text, index)
		if newline_width > 0 {
			if index+newline_width <= local {
				start = index+newline_width
				start_known = true
				index += newline_width
				continue
			}
			break
		}
		index += utf8_width_at(window.text, index)
	}
	end = len(window.text)
	end_known = window.ends_document
	index = local
	for index < len(window.text) {
		newline_width := newline_width_at(window.text, index)
		if newline_width > 0 {
			end = index
			end_known = true
			break
		}
		index += utf8_width_at(window.text, index)
	}
	return
}

@(private)
previous_boundary_local :: proc(window: Source_Window, local: int) -> int {
	if local <= 0 { return local }
	if local >= 2 && window.text[local-2] == '\r' && window.text[local-1] == '\n' { return local-2 }
	if window.text[local-1] == '\r' || window.text[local-1] == '\n' { return local-1 }
	start := max(0, local-4)
	for candidate in start..<local {
		if candidate+utf8_width_at(window.text, candidate) == local { return candidate }
	}
	return local-1
}

@(private)
next_boundary_local :: proc(window: Source_Window, local: int) -> int {
	if local >= len(window.text) { return local }
	if width := newline_width_at(window.text, local); width > 0 { return local+width }
	return local+utf8_width_at(window.text, local)
}

@(private)
grapheme_before_local :: proc(text: string, local: int) -> (start, end: int, found: bool) {
	if local <= 0 || local > len(text) { return }
	it := unicode_utf8.decode_grapheme_iterator_make(text)
	for {
		_, grapheme := unicode_utf8.decode_grapheme_iterate(&it) or_break
		grapheme_end := grapheme.byte_index + len(grapheme.text)
		if grapheme.byte_index < local && grapheme_end >= local {
			return grapheme.byte_index, grapheme_end, true
		}
	}
	return
}

@(private)
grapheme_after_local :: proc(text: string, local: int) -> (start, end: int, found: bool) {
	if local < 0 || local >= len(text) { return }
	it := unicode_utf8.decode_grapheme_iterator_make(text)
	for {
		_, grapheme := unicode_utf8.decode_grapheme_iterate(&it) or_break
		grapheme_end := grapheme.byte_index + len(grapheme.text)
		if grapheme_end > local {
			return grapheme.byte_index, grapheme_end, true
		}
	}
	return
}

@(private)
is_han_rune :: proc(r: rune) -> bool {
	return (r >= 0x3400 && r <= 0x4dbf) || (r >= 0x4e00 && r <= 0x9fff) ||
		(r >= 0xf900 && r <= 0xfaff) || (r >= 0x20000 && r <= 0x2fa1f) ||
		(r >= 0x30000 && r <= 0x323af)
}

@(private)
is_hiragana_rune :: proc(r: rune) -> bool {
	return (r >= 0x3040 && r <= 0x309f) || (r >= 0x1b001 && r <= 0x1b11f)
}

@(private)
is_katakana_rune :: proc(r: rune) -> bool {
	return (r >= 0x30a0 && r <= 0x30ff) || (r >= 0x31f0 && r <= 0x31ff) ||
		r == 0x1b000 || (r >= 0x1b120 && r <= 0x1b16f) || (r >= 0xff65 && r <= 0xff9f)
}

@(private)
word_class_for_rune :: proc(r: rune) -> word_class {
	switch {
	case unicode.is_space(r): return .Space
	case is_han_rune(r): return .Han
	case is_hiragana_rune(r): return .Hiragana
	case is_katakana_rune(r): return .Katakana
	case r == '_' || unicode.is_letter(r) || unicode.is_digit(r) || unicode.is_nonspacing_mark(r) ||
		unicode.is_spacing_mark(r) || unicode.is_enclosing_mark(r): return .Word
	case: return .Punctuation
	}
}

@(private)
word_left_local :: proc(window: Source_Window, local: int) -> (target: int, status: Status) {
	i := local
	for i > 0 {
		start := previous_boundary_local(window, i)
		class := word_class_at(window.text, start)
		i = start
		if class != .Space {
			for i > 0 {
				previous := previous_boundary_local(window, i)
				if word_class_at(window.text, previous) != class { break }
				i = previous
			}
			break
		}
	}
	if i == 0 {
		if window.starts_document { return 0, .Ok }
		return local, .Window_Edge
	}
	if cluster_start, cluster_end, found := grapheme_before_local(window.text, i); found && cluster_end > i {
		i = cluster_start
	}
	return i, .Ok
}

@(private)
word_right_local :: proc(window: Source_Window, local: int) -> (target: int, status: Status) {
	started := false
	active_class: word_class
	target = local
	i := local
	for i < len(window.text) {
		class := word_class_at(window.text, i)
		width := next_boundary_local(window, i) - i
		if width <= 0 { return local, .Invalid_Offset }
		if !started {
			if class == .Space { i += width; target = i; continue }
			started = true
			active_class = class
			i += width
			target = i
			continue
		}
		if class != active_class { break }
		i += width
		target = i
	}
	if !started {
		if window.ends_document { return len(window.text), .Ok }
		return local, .Window_Edge
	}
	if cluster_start, cluster_end, found := grapheme_before_local(window.text, target); found && cluster_end > target {
		target = cluster_end
	}
	if target == len(window.text) && !window.ends_document { return local, .Window_Edge }
	return target, .Ok
}

@(private)
word_class_at :: proc(text: string, local: int) -> word_class {
	r, width := unicode_utf8.decode_rune(text[local:])
	if width <= 0 { return .Punctuation }
	// Preserve the Scratchpad convention that malformed byte sequences are
	// individual punctuation units rather than word characters.
	if r == unicode.RUNE_ERROR && width == 1 && text[local] >= 0x80 { return .Punctuation }
	return word_class_for_rune(r)
}

@(private)
previous_line_bounds :: proc(window: Source_Window, current_start: int) -> (
	start: int,
	end: int,
	start_known: bool,
	end_known: bool,
	found: bool,
) {
	if current_start <= 0 { return }
	separator := current_start-1
	if window.text[separator] == '\n' && separator > 0 && window.text[separator-1] == '\r' {
		separator -= 1
	}
	if newline_width_at(window.text, separator) == 0 { return }
	end = separator
	start = 0
	start_known = window.starts_document
	index := 0
	for index < end {
		width := newline_width_at(window.text, index)
		if width > 0 && index+width <= end {
			start = index+width
			start_known = true
			index += width
		} else {
			index += utf8_width_at(window.text, index)
		}
	}
	end_known = true
	found = true
	return
}

@(private)
apply_caret :: proc(state: ^State, caret: int, extend: bool) {
	if !extend { state.anchor = caret }
	state.caret = caret
}

// move performs byte-coordinate caret navigation. Left/Right move by one
// Unicode grapheme cluster; word movement follows the class-run behavior used
// by Scratchpad. Up/Down preserve a byte column, clamp to the target line, and
// snap a destination inside a grapheme cluster to that cluster's start.
// Navigation that would cross an unknown source-window edge reports Window_Edge.
move :: proc(state: ^State, window: Source_Window, key: Key, extend := false) -> Status {
	if status := validate_state(state, window); status != .Ok { return status }
	local := state.caret-window.base_offset
	selection := selection_range(state^)
	if !extend && selection.active &&
		(key == .Left || key == .Right || key == .Word_Left || key == .Word_Right) {
		caret := selection.start
		if key == .Right || key == .Word_Right { caret = selection.end }
		if _, ok := window_local_offset(window, caret); !ok { return .Window_Edge }
		apply_caret(state, caret, false)
		state.has_preferred_column = false
		return .Ok
	}

	switch key {
	case .Left:
		if local == 0 {
			if window.starts_document { return .Document_Edge }
			return .Window_Edge
		}
		start, _, found := grapheme_before_local(window.text, local)
		if !found { return .Invalid_Offset }
		if start == 0 && !window.starts_document { return .Window_Edge }
		apply_caret(state, window.base_offset+start, extend)
		state.has_preferred_column = false
		return .Ok
	case .Right:
		if local == len(window.text) {
			if window.ends_document { return .Document_Edge }
			return .Window_Edge
		}
		start, end, found := grapheme_after_local(window.text, local)
		if !found { return .Invalid_Offset }
		if start == 0 && !window.starts_document { return .Window_Edge }
		if end == len(window.text) && !window.ends_document { return .Window_Edge }
		apply_caret(state, window.base_offset+end, extend)
		state.has_preferred_column = false
		return .Ok
	case .Word_Left:
		if local == 0 {
			if window.starts_document { return .Document_Edge }
			return .Window_Edge
		}
		target, status := word_left_local(window, local)
		if status == .Window_Edge { return status }
		if target == local && window.starts_document { return .Document_Edge }
		apply_caret(state, window.base_offset+target, extend)
		state.has_preferred_column = false
		return .Ok
	case .Word_Right:
		if local == len(window.text) {
			if window.ends_document { return .Document_Edge }
			return .Window_Edge
		}
		target, status := word_right_local(window, local)
		if status == .Window_Edge { return status }
		if target == local && window.ends_document { return .Document_Edge }
		apply_caret(state, window.base_offset+target, extend)
		state.has_preferred_column = false
		return .Ok
	case .Home, .End:
		start, end, start_known, end_known := line_bounds(window, local)
		if key == .Home {
			apply_caret(state, window.base_offset+start, extend)
			state.has_preferred_column = false
			if !start_known { return .Window_Edge }
		} else {
			apply_caret(state, window.base_offset+end, extend)
			state.has_preferred_column = false
			if !end_known { return .Window_Edge }
		}
		return .Ok
	case .Up, .Down:
		start, end, start_known, _ := line_bounds(window, local)
		if !start_known && !state.has_preferred_column { return .Window_Edge }
		column := local-start
		if state.has_preferred_column { column = state.preferred_byte_column }
		target_start := 0
		target_end := 0
		target_known := true
		if key == .Up {
			if start == 0 {
				if window.starts_document { return .Document_Edge }
				return .Window_Edge
			}
			prev_start, prev_end, prev_start_known, prev_end_known, found := previous_line_bounds(window, start)
			if !found { return .Document_Edge }
			if !prev_start_known { return .Window_Edge }
			target_start, target_end = prev_start, prev_end
			target_known = prev_end_known
		} else {
			if end == len(window.text) {
				if window.ends_document { return .Document_Edge }
				return .Window_Edge
			}
			newline_width := newline_width_at(window.text, end)
			target_start = end+newline_width
			_, target_end, _, target_known = line_bounds(window, target_start)
		}
		target_local := target_start+min(column, target_end-target_start)
		for !is_caret_boundary(window, target_local) && target_local > target_start { target_local -= 1 }
		if cluster_start, cluster_end, found := grapheme_before_local(window.text, target_local);
			found && cluster_end > target_local {
			target_local = cluster_start
		}
		apply_caret(state, window.base_offset+target_local, extend)
		state.preferred_byte_column = column
		state.has_preferred_column = true
		if column > target_end-target_start && !target_known { return .Window_Edge }
		return .Ok
	}
	return .Invalid_Offset
}
