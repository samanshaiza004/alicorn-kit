package editor_view

import "core:mem"
import "core:strings"
import alicorn "alicorn:runtime"
import editor_model "alikit:editor_model"
import ui "alicorn:ui"
import text_selection "alicorn:text_interaction"

State :: struct {
	model: editor_model.State,
	allocator: mem.Allocator,
	text_node: alicorn.Node_ID,
	scroll_node: alicorn.Node_ID,
	display_focus: int,
	drag: text_selection.Text_Selection_Drag_State,
	drag_active: bool,
	composition_active: bool,
	composition_start, composition_end: int,
	composition_text: string,
	composition_selection_start, composition_selection_end: int,
}

Options :: struct {
	label: string,
	height: f32,
	font_size: f32,
	padding: f32,
}

DEFAULT_OPTIONS :: Options{label="Text editor", height=320, font_size=15, padding=12}

Edit_Action :: enum { None, Replace, Copy, Cut, Paste, Undo, Redo }

// Edit borrows text from the current callback or source window. Consumers
// apply it synchronously and own the resulting document bytes.
Edit :: struct {
	action: Edit_Action,
	start, end: int,
	caret: int,
	text: string,
}

init :: proc(state: ^State, window: editor_model.Source_Window, caret: int = -1,
	allocator := context.allocator) -> editor_model.Status {
	if state == nil { return .Invalid_Window }
	resolved_caret := caret
	if resolved_caret < 0 { resolved_caret = window.base_offset }
	model, status := editor_model.new_state(window, resolved_caret)
	if status != .Ok { return status }
	state^ = State{model=model, allocator=allocator}
	return .Ok
}

destroy :: proc(state: ^State) {
	if state == nil { return }
	clear_composition(state)
	state^ = {}
}

document_changed :: proc(state: ^State, window: editor_model.Source_Window, caret: int) -> editor_model.Status {
	if state == nil { return .Stale_State }
	clear_composition(state)
	model, status := editor_model.new_state(window, clamp(caret, window.base_offset, window.base_offset+len(window.text)))
	if status != .Ok { return status }
	state.model = model
	state.drag_active = false
	state.drag = {}
	return .Ok
}

@(private)
clear_composition :: proc(state: ^State) {
	if len(state.composition_text) > 0 { delete(state.composition_text, state.allocator) }
	state.composition_text = ""
	state.composition_active = false
	state.composition_start = 0
	state.composition_end = 0
	state.composition_selection_start = 0
	state.composition_selection_end = 0
}

@(private)
options_resolve :: proc(options: Options) -> Options {
	result := options
	if result.label == "" { result.label = DEFAULT_OPTIONS.label }
	if result.height <= 0 { result.height = DEFAULT_OPTIONS.height }
	if result.font_size <= 0 { result.font_size = DEFAULT_OPTIONS.font_size }
	if result.padding < 0 { result.padding = DEFAULT_OPTIONS.padding }
	return result
}

@(private)
display_text :: proc(state: ^State, window: editor_model.Source_Window) -> string {
	if !state.composition_active { return window.text }
	start := clamp(state.composition_start-window.base_offset, 0, len(window.text))
	end := clamp(state.composition_end-window.base_offset, start, len(window.text))
	size := start + len(state.composition_text) + len(window.text)-end
	bytes, err := make([]u8, size, context.temp_allocator)
	if err != nil { return window.text }
	copy(bytes[:start], transmute([]u8)window.text[:start])
	copy(bytes[start:start+len(state.composition_text)], transmute([]u8)state.composition_text)
	copy(bytes[start+len(state.composition_text):], transmute([]u8)window.text[end:])
	return string(bytes)
}

@(private)
source_position_clamp :: proc(window: editor_model.Source_Window, position: int) -> int {
	return clamp(position, window.base_offset, window.base_offset+len(window.text))
}

build :: proc(
	ctx: ^ui.UI,
	state: ^State,
	window: editor_model.Source_Window,
	key: ui.UI_Key,
	options: Options = {},
) -> (text_node: alicorn.Node_ID) {
	if ctx == nil || ctx.runtime == nil || state == nil { return 0 }
	resolved := options_resolve(options)
	if state.model.window_id != window.window_id || state.model.revision != window.revision {
		// A caller that replaces its document must explicitly reconcile the view.
		// Refuse to expose stale coordinates as an editable selection.
		state.text_node = 0
		return 0
	}
	display := display_text(state, window)
	display_anchor := source_position_clamp(window, state.model.anchor)-window.base_offset
	display_focus := source_position_clamp(window, state.model.caret)-window.base_offset
	if state.composition_active {
		start := clamp(state.composition_start-window.base_offset, 0, len(window.text))
		display_anchor = start + clamp(state.composition_selection_start, 0, len(state.composition_text))
		display_focus = start + clamp(state.composition_selection_end, 0, len(state.composition_text))
	}
	state.display_focus = display_focus

	if ui.key_scope(ctx, key) {
		region, opened := ui.scroll_region_begin(ctx,
			ui.layout_style(.Column, width=-1, height=resolved.height, clip=true),
			key=ui.key_string("editor-scroll"), label=resolved.label, axes=.Vertical,
			focusable=true, content_height_auto=true)
		if opened {
			text_node = ui.text(ctx, display, key=ui.key_string("editor-text"),
				style=ui.layout_style(.Column, width=-1, height=-1, padding=resolved.padding),
				font=.Monospace, text_style=ui.Text_Style{font_size=resolved.font_size, overflow=.Wrap})
			state.text_node = text_node
			state.scroll_node = region.id
			focused := alicorn.focused_node(ctx.runtime) == text_node
			_ = alicorn.text_input_target(ctx, text_node)
			_ = alicorn.text_interaction(ctx, text_node,
				alicorn.Text_Position{display_anchor, .Leading},
				alicorn.Text_Position{display_focus, .Leading}, focused)
			_ = alicorn.semantic_description(ctx, .Text_Area, resolved.label,
				"Multiline editable text", display, actions={.Focus})
			_ = ui.interaction_scope(ctx, region.id, rawptr(state), alicorn.Interaction_Scope_Options{
				pointers={.Primary_Down},
			})
			for {
				event, found := ui.interaction_event_next(ctx, region.id)
				if !found { break }
				if event.kind == .Pointer { _ = handle_pointer_event(ctx, state, window, event) }
			}
			ui.scroll_region_end(ctx, region)
		}
	}
	return text_node
}

@(private)
pointer_position :: proc(state: ^State, rt: ^alicorn.Runtime, x, y: f32, window: editor_model.Source_Window) -> (absolute: int, ok: bool) {
	position, found := alicorn.text_node_hit_test(rt, state.text_node, x, y)
	if !found { return 0, false }
	local := text_selection.text_selection_position_normalize(window.text, position.byte)
	return window.base_offset + local, true
}

@(private)
handle_pointer_event :: proc(ctx: ^ui.UI, state: ^State, window: editor_model.Source_Window, event: alicorn.Interaction_Event) -> bool {
	if state.composition_active { return false }
	switch event.pointer.kind {
	case .Down:
		position, found := pointer_position(state, ctx.runtime, event.pointer.x, event.pointer.y, window)
		if !found { return false }
		local := position-window.base_offset
		shift := event.pointer.modifiers.shift
		drag, endpoints := text_selection.text_selection_drag_begin(
			window.text, local, event.pointer.click_count, shift, state.model.anchor-window.base_offset)
		state.drag = drag
		state.model.anchor = window.base_offset + endpoints.anchor
		state.model.caret = window.base_offset + endpoints.focus
		state.model.has_preferred_column = false
		state.drag_active = ui.pointer_capture_begin(ctx, state.scroll_node)
		return true
	case .Move:
		if !state.drag_active { return false }
		position, found := pointer_position(state, ctx.runtime, event.pointer.x, event.pointer.y, window)
		if !found { return false }
		endpoints, changed := text_selection.text_selection_drag_extend(window.text, state.drag, position-window.base_offset)
		if changed {
			state.model.anchor = window.base_offset + endpoints.anchor
			state.model.caret = window.base_offset + endpoints.focus
		}
		return changed
	case .Up:
		state.drag_active = false
		state.drag = {}
		return false
	case .Cancel:
		state.drag_active = false
		state.drag = {}
		return true
	}
	return false
}

@(private)
selected_range :: proc(state: ^State, window: editor_model.Source_Window) -> editor_model.Selection_Range {
	range := editor_model.selection_range(state.model)
	if !range.active { return range }
	return editor_model.Selection_Range{
		start=source_position_clamp(window, range.start),
		end=source_position_clamp(window, range.end),
		active=true,
	}
}

@(private)
edit_replace :: proc(start, end: int, text: string) -> Edit {
	return Edit{action=.Replace, start=start, end=end, caret=start+len(text), text=text}
}

@(private)
line_start :: proc(text: string, local: int, starts_document: bool) -> (index: int, known: bool) {
	index = clamp(local, 0, len(text))
	known = starts_document
	for index > 0 {
		if text[index-1] == '\n' || text[index-1] == '\r' { known = true; break }
		index -= 1
	}
	return index, known
}

@(private)
line_end :: proc(text: string, local: int, ends_document: bool) -> (index: int, known: bool) {
	index = clamp(local, 0, len(text))
	known = ends_document
	for index < len(text) {
		if text[index] == '\n' || text[index] == '\r' { known = true; break }
		index += 1
	}
	return index, known
}

handle_text_key :: proc(state: ^State, window: editor_model.Source_Window, event: alicorn.Application_Text_Key_Event) -> (handled: bool, edit: Edit) {
	if state == nil || state.model.window_id != window.window_id || state.model.revision != window.revision { return }
	if state.composition_active { return false, {} }
	range := selected_range(state, window)
	caret := source_position_clamp(window, state.model.caret)
	local := caret-window.base_offset

	#partial switch event.key {
	case .Copy:
		if range.active { return true, Edit{action=.Copy, start=range.start, end=range.end} }
		return true, {}
	case .Cut:
		if range.active { return true, Edit{action=.Cut, start=range.start, end=range.end} }
		return true, {}
	case .Paste:
		return true, Edit{action=.Paste, start=range.start, end=range.end}
	case .Undo: return true, Edit{action=.Undo}
	case .Redo: return true, Edit{action=.Redo}
	case .Select_All:
		state.model.anchor = window.base_offset
		state.model.caret = window.base_offset+len(window.text)
		state.model.has_preferred_column = false
		return true, {}
	case .Backspace, .Delete, .Delete_Word_Backward, .Delete_Word_Forward, .Delete_Line_Backward, .Delete_Line_Forward:
		if range.active { return true, edit_replace(range.start, range.end, "") }
		start, end := caret, caret
		#partial switch event.key {
		case .Backspace:
			temp := state.model
			status := editor_model.move(&temp, window, .Left)
			if status == .Ok { start = temp.caret }
		case .Delete:
			temp := state.model
			status := editor_model.move(&temp, window, .Right)
			if status == .Ok { end = temp.caret }
		case .Delete_Word_Backward:
			temp := state.model
			status := editor_model.move(&temp, window, .Word_Left)
			if status == .Ok { start = temp.caret }
		case .Delete_Word_Forward:
			temp := state.model
			status := editor_model.move(&temp, window, .Word_Right)
			if status == .Ok { end = temp.caret }
		case .Delete_Line_Backward:
			line_start_local, known := line_start(window.text, local, window.starts_document)
			if !known { return true, {} }
			start = window.base_offset + line_start_local
			if start == caret && start > window.base_offset {
				temp := state.model
				if editor_model.move(&temp, window, .Left) == .Ok { start = temp.caret }
			}
		case .Delete_Line_Forward:
			line_end_local, known := line_end(window.text, local, window.ends_document)
			if !known { return true, {} }
			end = window.base_offset + line_end_local
			if end == caret && end < window.base_offset+len(window.text) {
				if window.text[end-window.base_offset] == '\r' &&
					end-window.base_offset+1 < len(window.text) &&
					window.text[end-window.base_offset+1] == '\n' {
					end += 2
				} else {
					end += 1
				}
			}
		}
		if start == end { return true, {} }
		return true, edit_replace(start, end, "")
	case:
	}

	model_key: editor_model.Key
	move_count := 1
	#partial switch event.key {
	case .Left: model_key = .Left
	case .Right: model_key = .Right
	case .Word_Left: model_key = .Word_Left
	case .Word_Right: model_key = .Word_Right
	case .Home, .Line_Start: model_key = .Home
	case .End, .Line_End: model_key = .End
	case .Up: model_key = .Up
	case .Down: model_key = .Down
	case .Page_Up: model_key = .Up; move_count = 10
	case .Page_Down: model_key = .Down; move_count = 10
	case .Document_Start:
		state.model.caret = window.base_offset
		if !event.shift { state.model.anchor = state.model.caret }
		state.model.has_preferred_column = false
		return true, {}
	case .Document_End:
		state.model.caret = window.base_offset+len(window.text)
		if !event.shift { state.model.anchor = state.model.caret }
		state.model.has_preferred_column = false
		return true, {}
	case:
		return false, {}
	}
	for _ in 0..<move_count {
		_ = editor_model.move(&state.model, window, model_key, event.shift)
	}
	return true, {}
}

handle_text_input :: proc(state: ^State, window: editor_model.Source_Window, event: alicorn.Hosted_Text_Input_Event) -> Edit {
	if state == nil || state.model.window_id != window.window_id || state.model.revision != window.revision { return {} }
	switch event.kind {
	case .Preedit:
		if !state.composition_active {
			range := selected_range(state, window)
			state.composition_start = range.start
			state.composition_end = state.model.caret
			if range.active { state.composition_end = range.end }
			state.composition_active = true
		}
		if len(state.composition_text) > 0 { delete(state.composition_text, state.allocator) }
		copy, err := strings.clone(event.text, state.allocator)
		if err != nil { state.composition_text = "" } else { state.composition_text = copy }
		state.composition_selection_start = text_selection.text_selection_position_normalize(state.composition_text, event.selection_start_byte)
		state.composition_selection_end = text_selection.text_selection_position_normalize(state.composition_text, event.selection_end_byte)
		return {}
	case .Cancel:
		clear_composition(state)
		return {}
	case .Commit:
		start, end := state.model.anchor, state.model.caret
		if state.composition_active { start, end = state.composition_start, state.composition_end }
		clear_composition(state)
		if end < start { start, end = end, start }
		return edit_replace(start, end, event.text)
	}
	return {}
}

// replace_range returns a newly allocated source string. The caller owns it.
replace_range :: proc(source: string, start, end: int, replacement: string,
	allocator := context.allocator) -> (result: string, ok: bool) {
	start_local := clamp(start, 0, len(source))
	end_local := clamp(end, start_local, len(source))
	length := start_local + len(replacement) + len(source)-end_local
	if length == 0 { return "", true }
	bytes, err := make([]u8, length, allocator)
	if err != nil { return "", false }
	copy(bytes[:start_local], transmute([]u8)source[:start_local])
	copy(bytes[start_local:start_local+len(replacement)], transmute([]u8)replacement)
	copy(bytes[start_local+len(replacement):], transmute([]u8)source[end_local:])
	return string(bytes), true
}

// after_frame updates the native IME candidate anchor and reveals the visible
// caret after the new text run and scroll geometry have been laid out.
after_frame :: proc(state: ^State, rt: ^alicorn.Runtime) {
	if state == nil || rt == nil || state.text_node == 0 ||
		alicorn.focused_node(rt) != state.text_node { return }
	geometry := alicorn.text_node_caret_geometry(rt, state.text_node,
		alicorn.Text_Position{state.display_focus, .Leading})
	if !geometry.valid { return }
	_ = alicorn.text_input_target_area_set(rt, state.text_node,
		alicorn.Text_Input_Area{rect=geometry.rect})
	info, found := alicorn.node_info(rt, state.scroll_node)
	if !found || !info.scroll_geometry_resolved { return }
	viewport := info.scroll_viewport_bounds
	current := info.scroll_offset_y
	target := current
	if geometry.rect.y < viewport.y { target -= viewport.y-geometry.rect.y }
	if geometry.rect.y+geometry.rect.h > viewport.y+viewport.h {
		target += geometry.rect.y+geometry.rect.h-(viewport.y+viewport.h)
	}
	target = clamp(target, 0, max(info.scroll_content_height-info.scroll_viewport_height, 0))
	if abs(target-current) > 0.5 { _ = alicorn.scroll_region_set_offset(rt, state.scroll_node, target, "editor caret reveal") }
}
