param(
    [string]$Odin = 'odin'
)

$ErrorActionPreference = 'Stop'
$RepoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$AlicornRoot = Join-Path $RepoRoot 'alicorn'
$Lock = Get-Content -LiteralPath (Join-Path $RepoRoot 'dependencies.lock.json') -Raw | ConvertFrom-Json
. "$PSScriptRoot\alicorn_build.ps1"
$Contract = Get-AlicornBuildContract -AlicornRoot $AlicornRoot -Lock $Lock -Odin $Odin
$OdinPath = $Contract.odin.executable
$AlicornCollection = "-collection:alicorn=$AlicornRoot"
$AliKitCollection = "-collection:alikit=$RepoRoot"
# Each build below names the source collections it is meant to use.
$CompilerArguments = @($Contract.odin.compilerArguments | Where-Object { $_ -notlike '-collection:alicorn=*' })
$OutputRoot = Join-Path $RepoRoot 'out'
New-Item -ItemType Directory -Force -Path $OutputRoot | Out-Null
Copy-AlicornRuntime -Contract $Contract -Destination $OutputRoot

Push-Location $RepoRoot
try {
    & $OdinPath test palette_model '-define:ODIN_TEST_THREADS=1' "-out:$(Join-Path $OutputRoot 'palette_model_tests.exe')"
    if ($LASTEXITCODE -ne 0) { throw 'AliKit palette model tests failed.' }

    & $OdinPath test tree_model '-define:ODIN_TEST_THREADS=1' "-out:$(Join-Path $OutputRoot 'tree_model_tests.exe')"
    if ($LASTEXITCODE -ne 0) { throw 'AliKit tree model tests failed.' }

    & $OdinPath test editor_model '-define:ODIN_TEST_THREADS=1' "-out:$(Join-Path $OutputRoot 'editor_model_tests.exe')"
    if ($LASTEXITCODE -ne 0) { throw 'AliKit editor model tests failed.' }

    $EditorViewTestArgs = @(
        'test', 'editor_view',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'editor_view_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @EditorViewTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit editor view tests failed.' }

    $NotepadTestArgs = @(
        'test', 'examples/notepad',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'notepad_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @NotepadTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit Notepad TestUI suite failed.' }

    $ThemeContractTestArgs = @(
        'test', 'theme_contract',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'theme_contract_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @ThemeContractTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit theme contract tests failed.' }

    $SelectionTestArgs = @(
        'test', 'selection',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'selection_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @SelectionTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit selection tests failed.' }

    $RadioGroupTestArgs = @(
        'test', 'radio_group',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'radio_group_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @RadioGroupTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit radio group tests failed.' }

    $ProgressTestArgs = @(
        'test', 'progress',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'progress_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @ProgressTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit progress tests failed.' }

    $SegmentedTestArgs = @(
        'test', 'segmented',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'segmented_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @SegmentedTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit segmented tests failed.' }

    $SelectionStylesTestArgs = @(
        'test', 'examples/selection_styles',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'selection_styles_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @SelectionStylesTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit selection styles tests failed.' }

    $NoticesTestArgs = @(
        'test', 'notices',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'notices_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @NoticesTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit notices tests failed.' }

    $SidebarTestArgs = @(
        'test', 'sidebar',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'sidebar_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @SidebarTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit sidebar tests failed.' }

    $TableTestArgs = @(
        'test', 'table',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'table_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @TableTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit table tests failed.' }

    $TableReferenceTestArgs = @(
        'test', 'examples/table',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'table_reference_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @TableReferenceTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit table reference accessibility tests failed.' }

    $DataGridTestArgs = @(
        'test', 'data_grid',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'data_grid_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @DataGridTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit data grid tests failed.' }

    $DataGridReferenceTestArgs = @(
        'test', 'examples/data_grid',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'data_grid_reference_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @DataGridReferenceTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit data grid reference layout tests failed.' }

    $ScrollAreaTestArgs = @(
        'test', 'scroll_area',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'scroll_area_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @ScrollAreaTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit scroll area tests failed.' }

    $TerminalViewTestArgs = @(
        'test', 'terminal_view',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'terminal_view_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @TerminalViewTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit terminal view tests failed.' }

    $MenuTestArgs = @(
        'test', 'menu',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'menu_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @MenuTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit menu tests failed.' }

    $DialogTestArgs = @(
        'test', 'dialog',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'dialog_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @DialogTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit dialog tests failed.' }

    $PaletteTestArgs = @(
        'test', 'command_palette',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'command_palette_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @PaletteTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit retained command palette tests failed.' }

    $TreeTestArgs = @(
        'test', 'tree_view',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'tree_view_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @TreeTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit retained Tree View tests failed.' }

    $PartsTestArgs = @(
        'test', 'palette_parts',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'palette_parts_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @PartsTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit parts-based palette tests failed.' }

    $IconPickerTestArgs = @(
        'test', 'icon_picker',
        '-define:ODIN_TEST_THREADS=1',
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'icon_picker_tests.exe')"
    ) + $CompilerArguments
    & $OdinPath @IconPickerTestArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit icon picker tests failed.' }

    $ExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\command_palette'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'command_palette_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @ExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native example failed to compile.' }

    $CommandPaletteQuickStartArgs = @(
        'build', (Join-Path $RepoRoot 'examples\command_palette_quick_start'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'command_palette_quick_start.exe')"
    ) + $CompilerArguments
    & $OdinPath @CommandPaletteQuickStartArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit command palette quick-start failed to compile.' }

    $CommandPalettePartsExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\command_palette_parts'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'command_palette_parts_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @CommandPalettePartsExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native command palette parts example failed to compile.' }

    $CommandPaletteCompositionExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\command_palette_composition'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'command_palette_composition_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @CommandPaletteCompositionExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native command palette composition example failed to compile.' }

    $TreeExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\tree_view'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'tree_view_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @TreeExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native Tree View example failed to compile.' }

    $RadioGroupExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\radio_group'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'radio_group_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @RadioGroupExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native radio group example failed to compile.' }

    $RadioGroupPartsExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\radio_group_parts'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'radio_group_parts_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @RadioGroupPartsExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native radio group parts example failed to compile.' }

    $RadioGroupCompositionExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\radio_group_composition'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'radio_group_composition_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @RadioGroupCompositionExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native radio group composition example failed to compile.' }

    $ProgressExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\progress'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'progress_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @ProgressExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native progress example failed to compile.' }

    $ProgressPartsExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\progress_parts'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'progress_parts_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @ProgressPartsExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native progress parts example failed to compile.' }

    $ProgressCompositionExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\progress_composition'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'progress_composition_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @ProgressCompositionExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native progress composition example failed to compile.' }

    $SegmentedExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\segmented'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'segmented_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @SegmentedExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native segmented example failed to compile.' }

    $NoticesExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\notices'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'notices_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @NoticesExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native notices example failed to compile.' }

    $SidebarExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\sidebar'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'sidebar_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @SidebarExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native sidebar example failed to compile.' }

    $SidebarPartsExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\sidebar_parts'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'sidebar_parts_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @SidebarPartsExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native sidebar parts example failed to compile.' }

    $SidebarCompositionExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\sidebar_composition'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'sidebar_composition_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @SidebarCompositionExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native sidebar composition example failed to compile.' }

    $TableExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\table'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'table_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @TableExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native table example failed to compile.' }

    $DataGridExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\data_grid'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'data_grid_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @DataGridExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native data grid example failed to compile.' }

    $DataGridQuickStartArgs = @(
        'build', (Join-Path $RepoRoot 'examples\data_grid_quick_start'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'data_grid_quick_start.exe')"
    ) + $CompilerArguments
    & $OdinPath @DataGridQuickStartArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit data grid quick-start failed to compile.' }

    $ScrollAreaExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\scroll_area'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'scroll_area_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @ScrollAreaExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native scroll area example failed to compile.' }

    $TerminalViewExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\terminal_viewer'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'terminal_viewer_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @TerminalViewExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native terminal viewer example failed to compile.' }

    $MenuExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\menu'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'menu_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @MenuExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native menu example failed to compile.' }

    $MenuPartsExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\menu_parts'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'menu_parts_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @MenuPartsExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native menu parts example failed to compile.' }

    $MenuCompositionExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\menu_composition'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'menu_composition_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @MenuCompositionExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native menu composition example failed to compile.' }

    $DialogExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\dialog'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'dialog_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @DialogExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native dialog example failed to compile.' }

    $DialogQuickStartArgs = @(
        'build', (Join-Path $RepoRoot 'examples\dialog_quick_start'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'dialog_quick_start.exe')"
    ) + $CompilerArguments
    & $OdinPath @DialogQuickStartArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit dialog quick-start failed to compile.' }

    $NotepadExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\notepad'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'notepad_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @NotepadExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native Notepad example failed to compile.' }
    $PalettePartsExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\palette_parts'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'palette_parts_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @PalettePartsExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native palette parts example failed to compile.' }

    $IconPickerExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\icon_picker'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'icon_picker_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @IconPickerExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native icon picker example failed to compile.' }

    $IconPickerQuickStartArgs = @(
        'build', (Join-Path $RepoRoot 'examples\icon_picker_quick_start'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'icon_picker_quick_start.exe')"
    ) + $CompilerArguments
    & $OdinPath @IconPickerQuickStartArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit icon picker quick-start failed to compile.' }

    $IconPickerPartsExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\icon_picker_parts'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'icon_picker_parts_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @IconPickerPartsExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native icon picker parts example failed to compile.' }

    $IconPickerCompositionExampleArgs = @(
        'build', (Join-Path $RepoRoot 'examples\icon_picker_composition'),
        $AlicornCollection,
        $AliKitCollection,
        "-out:$(Join-Path $OutputRoot 'icon_picker_composition_example.exe')"
    ) + $CompilerArguments
    & $OdinPath @IconPickerCompositionExampleArgs
    if ($LASTEXITCODE -ne 0) { throw 'AliKit native icon picker composition example failed to compile.' }

    # Prove the composite is copyable source: copy the package beside a tiny
    # consumer and compile it without the AliKit collection. Native host builds
    # still receive the pinned AccessKit compiler arguments.
    $CopyableRoot = Join-Path $OutputRoot 'copyable'
    if (Test-Path -LiteralPath $CopyableRoot) { Remove-Item -LiteralPath $CopyableRoot -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $CopyableRoot | Out-Null
    Copy-Item -LiteralPath (Join-Path $RepoRoot 'icon_picker') -Destination (Join-Path $CopyableRoot 'icon_picker') -Recurse
    $CopyableConsumer = @'
package main

import alicorn "alicorn:runtime"
import ui "alicorn:ui"
import picker "./icon_picker"

App :: struct {
	state: picker.State,
	choices: [2]picker.Choice,
}

render :: proc(app: ^App, ctx: ^ui.UI) {
	event := picker.picker(ctx, &app.state, app.choices[:],
		picker.Options{accessible_label="Copied icons"}, key=alicorn.key_string("copied-picker"), instance_id=1)
	if event.kind == .Activated { app.state.selected_key = event.key }
}

main :: proc() {
	app := App{choices={picker.Choice{key=1, label="One", icon=.Search}, picker.Choice{key=2, label="Two", icon=.File}}}
	if !picker.init(&app.state) { return }
	defer picker.destroy(&app.state)
	ui.run(&app, render, title="copyable icon picker", smoke=true)
}
'@
    Set-Content -LiteralPath (Join-Path $CopyableRoot 'main.odin') -Value $CopyableConsumer -NoNewline
    $CopyableArgs = @(
        'build', $CopyableRoot,
        $AlicornCollection,
        "-out:$(Join-Path $OutputRoot 'icon_picker_copyable.exe')"
    ) + $CompilerArguments
    & $OdinPath @CopyableArgs
    if ($LASTEXITCODE -ne 0) { throw 'The copied icon picker source failed to build without the AliKit collection.' }
} finally {
    Pop-Location
}
