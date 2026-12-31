package main

import "core:mem"
import "core:strings"
import alicorn "alicorn:runtime"
import editor_model "alikit:editor_model"
import editor_view "alikit:editor_view"
import ui "alicorn:ui"

History_Entry :: struct {
	text: string,
	caret: int,
}

MAX_HISTORY_ENTRIES :: 64

App :: struct {
	text: string,
	text_owned: bool,
	revision: u64,
	view: editor_view.State,
	undo, redo: [dynamic]History_Entry,
}

document_window :: proc(app: ^App) -> editor_model.Source_Window {
	return editor_model.Source_Window{
		window_id=1,
		revision=app.revision,
		text=app.text,
		starts_document=true,
		ends_document=true,
	}
}

history_push :: proc(entries: ^[dynamic]History_Entry, text: string, caret: int) -> bool {
	copy, err := strings.clone(text, context.allocator)
	if err != nil { return false }
	append(entries, History_Entry{copy, caret})
	if len(entries^) > MAX_HISTORY_ENTRIES {
		oldest := entries^[0]
		if len(oldest.text) > 0 { delete(oldest.text) }
		for index in 1..<len(entries^) { entries^[index-1] = entries^[index] }
		resize(entries, len(entries^)-1)
	}
	return true
}

history_clear :: proc(entries: ^[dynamic]History_Entry) {
	for entry in entries^ {
		if len(entry.text) > 0 { delete(entry.text) }
	}
	clear(entries)
}

text_replace_owned :: proc(app: ^App, start, end: int, replacement: string) -> bool {
	next, ok := editor_view.replace_range(app.text, start, end, replacement, context.allocator)
	if !ok { return false }
	old_caret := app.view.model.caret
	_ = history_push(&app.undo, app.text, old_caret)
	history_clear(&app.redo)
	if app.text_owned && len(app.text) > 0 { delete(app.text) }
	app.text = next
	app.text_owned = true
	app.revision += 1
	_ = editor_view.document_changed(&app.view, document_window(app), start+len(replacement))
	return true
}

history_restore :: proc(app: ^App, from, to: ^[dynamic]History_Entry) {
	if len(from^) == 0 { return }
	last := len(from^)-1
	entry := from^[last]
	from^[last] = {}
	resize(&from^, last)
	_ = history_push(to, app.text, app.view.model.caret)
	if app.text_owned && len(app.text) > 0 { delete(app.text) }
	app.text = entry.text
	app.text_owned = true
	app.revision += 1
	_ = editor_view.document_changed(&app.view, document_window(app), entry.caret)
}

apply_edit :: proc(app: ^App, ctx: alicorn.Application_Context, edit: editor_view.Edit) {
	switch edit.action {
	case .None:
	case .Replace:
		_ = text_replace_owned(app, edit.start, edit.end, edit.text)
	case .Copy:
		if edit.start >= 0 && edit.end <= len(app.text) && edit.start <= edit.end {
			_ = ui.clipboard_set_window(ctx, app.text[edit.start:edit.end])
		}
	case .Cut:
		if edit.start >= 0 && edit.end <= len(app.text) && edit.start <= edit.end {
			_ = ui.clipboard_set_window(ctx, app.text[edit.start:edit.end])
			_ = text_replace_owned(app, edit.start, edit.end, "")
		}
	case .Paste:
		text, available := ui.clipboard_get_window(ctx, context.temp_allocator)
		if available { _ = text_replace_owned(app, edit.start, edit.end, text) }
	case .Undo:
		history_restore(app, &app.undo, &app.redo)
	case .Redo:
		history_restore(app, &app.redo, &app.undo)
	}
}

render :: proc(app: ^App, ctx: ^ui.UI) {
	if ui.column(ctx, key=alicorn.key_string("notepad-root"), width=-1, height=-1, grow=1,
		padding=28, gap=18, label="Notepad") {
		_ = ui.text(ctx, "Untitled note", size=28)
		_ = ui.text(ctx, "A small native multiline editor", color=ui.style_color(ctx, .Muted_Text))
		if ui.panel(ctx, key=alicorn.key_string("notepad-editor-panel"), width=-1, height=-1,
			grow=1, padding=4, fill=ui.style_color(ctx, .Surface), label="Document") {
			_ = editor_view.build(ctx, &app.view, document_window(app),
				alicorn.key_string("document"), editor_view.Options{
					label="Document", height=480, font_size=15, padding=16,
				})
		}
		_ = ui.text(ctx,
			"Type to edit · Shift+Arrow selects · Ctrl/Command+A selects all · Ctrl/Command+Z undo",
			color=ui.style_color(ctx, .Muted_Text), size=13)
	}
}

on_text_key :: proc(
	app: ^App,
	ctx: alicorn.Application_Context,
	owner: alicorn.Node_ID,
	event: alicorn.Application_Text_Key_Event,
) -> bool {
	if owner != app.view.text_node { return false }
	handled, edit := editor_view.handle_text_key(&app.view, document_window(app), event)
	apply_edit(app, ctx, edit)
	return handled
}

on_text_input :: proc(
	app: ^App,
	ctx: alicorn.Application_Context,
	owner: alicorn.Node_ID,
	event: alicorn.Hosted_Text_Input_Event,
) {
	if owner != app.view.text_node { return }
	edit := editor_view.handle_text_input(&app.view, document_window(app), event)
	apply_edit(app, ctx, edit)
}

after_frame :: proc(app: ^App, ctx: alicorn.Application_Context) {
	editor_view.after_frame(&app.view, cast(^alicorn.Runtime)ctx)
}

on_stop :: proc(app: ^App) {
	if app.text_owned && len(app.text) > 0 { delete(app.text) }
	history_clear(&app.undo)
	history_clear(&app.redo)
	delete(app.undo)
	delete(app.redo)
	editor_view.destroy(&app.view)
}

main :: proc() {
	app := App{
		text="Write a note here.\n\nThe editor wraps long lines and keeps your text in application-owned memory.",
		revision=1,
		undo=make([dynamic]History_Entry, 0, 32, context.allocator),
		redo=make([dynamic]History_Entry, 0, 32, context.allocator),
	}
	window := document_window(&app)
	if editor_view.init(&app.view, window, 0, context.allocator) != .Ok { return }
	program := alicorn.Program(App){
		render=render,
		on_text_key=on_text_key,
		on_text_input=on_text_input,
		on_after_frame=after_frame,
		on_stop=on_stop,
	}
	ui.run(&app, program, title="Notepad", width=960, height=700)
}
