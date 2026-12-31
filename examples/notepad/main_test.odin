package main

import "core:testing"
import "core:strings"
import alicorn "alicorn:runtime"
import editor_view "alikit:editor_view"
import testui "alicorn:testui"
import ui "alicorn:ui"

notepad_test_make_app :: proc(text: string, caret: int) -> App {
	app := App{
		text=text,
		revision=1,
		undo=make([dynamic]History_Entry, 0, 8, context.allocator),
		redo=make([dynamic]History_Entry, 0, 8, context.allocator),
	}
	_ = editor_view.init(&app.view, document_window(&app), caret, context.allocator)
	return app
}

notepad_test_program :: proc() -> alicorn.Program(App) {
	return alicorn.Program(App){
		render=render,
		on_text_key=on_text_key,
		on_text_input=on_text_input,
		on_after_frame=after_frame,
	}
}

notepad_test_destroy_app :: proc(app: ^App) {
	if app.text_owned && len(app.text) > 0 { delete(app.text) }
	history_clear(&app.undo)
	history_clear(&app.redo)
	delete(app.undo)
	delete(app.redo)
	editor_view.destroy(&app.view)
}

notepad_test_focus_editor :: proc(t: ^testing.T, handle: ^testui.Test_Handle(App), app: ^App) -> bool {
	found := testui.find(handle, testui.Query{role=.Text_Area, name="Document", match_role=true, match_name=true})
	defer testui.destroy_find_result(&found)
	if !testing.expect(t, found.match == .Unique, "the Notepad document should expose one multiline text area") { return false }
	if !testing.expect(t, testui.click(handle, &found.element) == .Ok,
		"the editor's visible text surface should accept pointer focus") { return false }
	return testing.expect(t, alicorn.focused_node(handle.runtime) == app.view.text_node,
		"the accessible text area should own native text input after a click")
}

@(test)
test_notepad_text_commit_copy_cut_paste_and_history :: proc(t: ^testing.T) {
	app := notepad_test_make_app("A😀B", 1)
	defer notepad_test_destroy_app(&app)
	handle, status := testui.open(&app, notepad_test_program(), width=560, height=400)
	if !testing.expect(t, status == .Ok, "Notepad should open with the headless Alicorn host") {
		if handle.runtime != nil { testui.close(&handle) }
		return
	}
	defer testui.close(&handle)
	if !notepad_test_focus_editor(t, &handle, &app) { return }
	app.view.model.anchor, app.view.model.caret = 1, 1

	status = testui.type_text(&handle, "!")
	if !testing.expectf(t, status == .Ok && app.text == "A!😀B" && app.revision == 2,
		"committed text should update only caller-owned document bytes and revision (status=%v text=%s rev=%d focused=%d target=%d)",
		status, app.text, app.revision, alicorn.focused_node(handle.runtime), app.view.text_node) { return }
	status = testui.step(&handle, testui.Input{kind=.Key, key=.Undo})
	if !testing.expect(t, status == .Ok && app.text == "A😀B" && app.revision == 3,
		"Undo should restore the caller-owned document snapshot") { return }
	status = testui.step(&handle, testui.Input{kind=.Key, key=.Redo})
	if !testing.expect(t, status == .Ok && app.text == "A!😀B" && app.revision == 4,
		"Redo should replay the application-owned history entry") { return }

	app.view.model.anchor, app.view.model.caret = 1, 2
	status = testui.step(&handle, testui.Input{kind=.Key, key=.Copy})
	testing.expect(t, status == .Ok && testui.clipboard_text(&handle) == "!",
		"Copy should send the selected UTF-8 byte range to the host clipboard")
	app.view.model.anchor, app.view.model.caret = 0, 1
	status = testui.step(&handle, testui.Input{kind=.Key, key=.Cut})
	if !testing.expect(t, status == .Ok && app.text == "!😀B" && testui.clipboard_text(&handle) == "A",
		"Cut should copy then remove the selected source range") { return }
	app.view.model.anchor, app.view.model.caret = 0, 0
	status = testui.step(&handle, testui.Input{kind=.Key, key=.Paste})
	testing.expect(t, status == .Ok && app.text == "A!😀B",
		"Paste should use the host clipboard and the current selection")
}

@(test)
test_notepad_ime_preedit_cancel_and_commit :: proc(t: ^testing.T) {
	app := notepad_test_make_app("ab", 1)
	defer notepad_test_destroy_app(&app)
	handle, status := testui.open(&app, notepad_test_program(), width=560, height=400)
	if !testing.expect(t, status == .Ok, "Notepad should open for the IME test") {
		if handle.runtime != nil { testui.close(&handle) }
		return
	}
	defer testui.close(&handle)
	if !notepad_test_focus_editor(t, &handle, &app) { return }
	app.view.model.anchor, app.view.model.caret = 1, 1

	status = testui.step(&handle, testui.Input{kind=.Text_Preedit, text="かな", selection_start_byte=3, selection_end_byte=6})
	if !testing.expect(t, status == .Ok && app.text == "ab" && app.view.composition_active,
		"IME preedit should remain a view projection until commit") { return }
	status = testui.step(&handle, testui.Input{kind=.Text_Cancel})
	if !testing.expect(t, status == .Ok && app.text == "ab" && !app.view.composition_active,
		"IME cancellation should restore the original caller-owned bytes") { return }
	status = testui.step(&handle, testui.Input{kind=.Text_Preedit, text="é", selection_start_byte=2, selection_end_byte=2})
	if !testing.expect(t, status == .Ok && app.text == "ab" && app.view.composition_active,
		"a second preedit should again remain uncommitted") { return }
	status = testui.type_text(&handle, "é")
	testing.expectf(t, status == .Ok && app.text == "aéb" && !app.view.composition_active,
		"IME commit should replace the captured composition range in the document (status=%v text=%s composing=%v owner=%d target=%d)",
		status, app.text, app.view.composition_active, alicorn.focused_node(handle.runtime), app.view.text_node)
}

@(test)
test_notepad_pointer_drag_selects_text :: proc(t: ^testing.T) {
	app := notepad_test_make_app("hello", 0)
	defer notepad_test_destroy_app(&app)
	handle, status := testui.open(&app, notepad_test_program(), width=560, height=400)
	if !testing.expect(t, status == .Ok, "Notepad should open for pointer selection") {
		if handle.runtime != nil { testui.close(&handle) }
		return
	}
	defer testui.close(&handle)
	if !notepad_test_focus_editor(t, &handle, &app) { return }

	start := alicorn.text_node_caret_geometry(handle.runtime, app.view.text_node, alicorn.Text_Position{0, .Leading})
	finish := alicorn.text_node_caret_geometry(handle.runtime, app.view.text_node, alicorn.Text_Position{len(app.text), .Leading})
	if !testing.expect(t, start.valid && finish.valid,
		"laid-out text should expose caret geometry at both selection endpoints") { return }
	status = testui.step(&handle, testui.Input{kind=.Pointer,
		pointer=alicorn.Pointer_Event{kind=.Down, x=start.rect.x+1, y=start.rect.y+start.rect.h/2,
			button=alicorn.POINTER_BUTTON_PRIMARY, click_count=1}})
	if !testing.expect(t, status == .Ok && app.view.drag_active,
		"pointer down should start an editor selection drag") { return }
	status = testui.step(&handle, testui.Input{kind=.Pointer,
		pointer=alicorn.Pointer_Event{kind=.Move, x=finish.rect.x, y=finish.rect.y+finish.rect.h/2,
			button=alicorn.POINTER_BUTTON_PRIMARY}})
	if !testing.expect(t, status == .Ok, "captured pointer movement should extend the editor selection") { return }
	status = testui.step(&handle, testui.Input{kind=.Pointer,
		pointer=alicorn.Pointer_Event{kind=.Up, x=finish.rect.x, y=finish.rect.y+finish.rect.h/2,
			button=alicorn.POINTER_BUTTON_PRIMARY}})
	testing.expect(t, status == .Ok && !app.view.drag_active &&
		app.view.model.anchor == 0 && app.view.model.caret == len(app.text),
		"pointer release should leave a complete grapheme-aligned selection")
}

@(test)
test_notepad_reveals_caret_in_long_wrapped_document :: proc(t: ^testing.T) {
	text, alloc_err := strings.repeat("A long note line with wrapping content.\n", 40, context.allocator)
	if !testing.expect(t, alloc_err == nil, "long wrapped test source should allocate") { return }
	app := notepad_test_make_app(text, len(text))
	app.text_owned = true
	defer notepad_test_destroy_app(&app)
	handle, status := testui.open(&app, notepad_test_program(), width=560, height=400)
	if !testing.expect(t, status == .Ok, "Notepad should open a long document") {
		if handle.runtime != nil { testui.close(&handle) }
		return
	}
	defer testui.close(&handle)
	start := alicorn.text_node_caret_geometry(handle.runtime, app.view.text_node, alicorn.Text_Position{0, .Leading})
	if !testing.expect(t, start.valid, "the first visible text line should expose caret geometry") { return }
	status = testui.step(&handle, testui.Input{kind=.Pointer,
		pointer=alicorn.Pointer_Event{kind=.Down, x=start.rect.x+1, y=start.rect.y+start.rect.h/2,
			button=alicorn.POINTER_BUTTON_PRIMARY, click_count=1}})
	if !testing.expect(t, status == .Ok, "a pointer press on a visible long-document row should reach the editor") { return }
	status = testui.step(&handle, testui.Input{kind=.Pointer,
		pointer=alicorn.Pointer_Event{kind=.Up, x=start.rect.x+1, y=start.rect.y+start.rect.h/2,
			button=alicorn.POINTER_BUTTON_PRIMARY}})
	if !testing.expect(t, status == .Ok && alicorn.focused_node(handle.runtime) == app.view.text_node,
		"the visible long-document row should focus the text input target") { return }
	app.view.model.anchor, app.view.model.caret = len(app.text), len(app.text)
	alicorn.invalidate_root(handle.runtime, "test moved caret to end of long note")
	if !testing.expect(t, testui.describe_once(&handle), "the editor should lay out after the caret move") { return }
	info, found := alicorn.node_info(handle.runtime, app.view.scroll_node)
	testing.expectf(t, found && info.scroll_offset_y > 0,
		"after-frame caret geometry should reveal the last wrapped line (found=%v offset=%.1f content=%.1f viewport=%.1f)",
		found, info.scroll_offset_y, info.scroll_content_height, info.scroll_viewport_height)
}
