package editor_view

import "core:testing"
import alicorn "alicorn:runtime"
import editor_model "alikit:editor_model"

@(test)
test_replace_range_keeps_utf8_bytes_outside_replacement :: proc(t: ^testing.T) {
	source := "A😀B"
	result, ok := replace_range(source, 1, 5, "é")
	defer if ok { delete(result) }
	testing.expect(t, ok && result == "AéB",
		"replacement ranges use UTF-8 byte coordinates and preserve surrounding scalars")
}

@(test)
test_selection_delete_uses_grapheme_navigation :: proc(t: ^testing.T) {
	window := editor_model.Source_Window{
		window_id=9,
		revision=1,
		text="a😀b",
		starts_document=true,
		ends_document=true,
	}
	state: State
	if !testing.expect(t, init(&state, window, 1) == .Ok, "editor state should initialize at a grapheme boundary") {
		return
	}
	defer destroy(&state)

	handled, _ := handle_text_key(&state, window, alicorn.Application_Text_Key_Event{key=.Right, shift=true})
	if !testing.expect(t, handled && state.model.anchor == 1 && state.model.caret == 5,
		"Shift+Right should select one full emoji grapheme") { return }
	edit: Edit
	handled, edit = handle_text_key(&state, window, alicorn.Application_Text_Key_Event{key=.Backspace})
	testing.expect(t, handled && edit.action == .Replace && edit.start == 1 && edit.end == 5 && edit.text == "",
		"Backspace should delete the selected grapheme as one source range")
}

@(test)
test_word_navigation_and_source_revision_guard :: proc(t: ^testing.T) {
	window := editor_model.Source_Window{
		window_id=10,
		revision=4,
		text="one two",
		starts_document=true,
		ends_document=true,
	}
	state: State
	if !testing.expect(t, init(&state, window, 0) == .Ok, "editor state should initialize") { return }
	defer destroy(&state)
	handled, _ := handle_text_key(&state, window, alicorn.Application_Text_Key_Event{key=.Word_Right})
	testing.expect(t, handled && state.model.caret == 3,
		"Word+Right should advance by the model's word navigation policy")
	changed := window
	changed.revision += 1
	edit: Edit
	handled, edit = handle_text_key(&state, changed, alicorn.Application_Text_Key_Event{key=.Right})
	testing.expect(t, !handled && edit.action == .None,
		"a stale view must not submit edits against a new source revision")
}

@(test)
test_preedit_cancel_restores_source_and_commit_emits_one_replace :: proc(t: ^testing.T) {
	window := editor_model.Source_Window{
		window_id=11,
		revision=2,
		text="note",
		starts_document=true,
		ends_document=true,
	}
	state: State
	if !testing.expect(t, init(&state, window, 2) == .Ok, "editor state should initialize") { return }
	defer destroy(&state)

	edit := handle_text_input(&state, window, alicorn.Hosted_Text_Input_Event{
		kind=.Preedit, text="かな", selection_start_byte=3, selection_end_byte=6,
	})
	if !testing.expect(t, edit.action == .None && state.composition_active && state.composition_text == "かな",
		"IME preedit should be displayed as a temporary composition without mutating source") { return }
	_ = handle_text_input(&state, window, alicorn.Hosted_Text_Input_Event{kind=.Cancel})
	if !testing.expect(t, !state.composition_active && state.composition_text == "",
		"composition cancellation should restore the unmodified source projection") { return }

	_ = handle_text_input(&state, window, alicorn.Hosted_Text_Input_Event{kind=.Preedit, text="é"})
	edit = handle_text_input(&state, window, alicorn.Hosted_Text_Input_Event{kind=.Commit, text="é"})
	testing.expect(t, !state.composition_active && edit.action == .Replace &&
		edit.start == 2 && edit.end == 2 && edit.text == "é" && edit.caret == 4,
		"IME commit should return one caller-owned source replacement")
}

@(test)
test_line_deletion_removes_complete_crlf_sequence :: proc(t: ^testing.T) {
	window := editor_model.Source_Window{
		window_id=12,
		revision=1,
		text="a\r\nb",
		starts_document=true,
		ends_document=true,
	}
	state: State
	if !testing.expect(t, init(&state, window, 3) == .Ok, "caret should initialize at line two") { return }
	defer destroy(&state)
	handled, edit := handle_text_key(&state, window, alicorn.Application_Text_Key_Event{key=.Delete_Line_Backward})
	testing.expect(t, handled && edit.action == .Replace && edit.start == 1 && edit.end == 3,
		"line-backward deletion from column zero should remove both CRLF bytes")

	state.model.caret, state.model.anchor = 1, 1
	handled, edit = handle_text_key(&state, window, alicorn.Application_Text_Key_Event{key=.Delete_Line_Forward})
	testing.expect(t, handled && edit.action == .Replace && edit.start == 1 && edit.end == 3,
		"line-forward deletion at line end should remove both CRLF bytes")
}

@(test)
test_line_deletion_does_not_guess_at_bounded_window_edges :: proc(t: ^testing.T) {
	window := editor_model.Source_Window{
		window_id=13,
		revision=1,
		base_offset=200,
		text="partial line",
		starts_document=false,
		ends_document=false,
	}
	state: State
	if !testing.expect(t, init(&state, window, 205) == .Ok, "caret should initialize inside a bounded line window") { return }
	defer destroy(&state)
	handled, edit := handle_text_key(&state, window, alicorn.Application_Text_Key_Event{key=.Delete_Line_Backward})
	testing.expect(t, handled && edit.action == .None,
		"backward line deletion should not remove a prefix whose logical line start is outside the window")
	state.model.caret, state.model.anchor = 212, 212
	handled, edit = handle_text_key(&state, window, alicorn.Application_Text_Key_Event{key=.Delete_Line_Forward})
	testing.expect(t, handled && edit.action == .None,
		"forward line deletion should not remove a suffix whose logical line end is outside the window")
}
