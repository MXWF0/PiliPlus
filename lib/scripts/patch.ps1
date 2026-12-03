param(
    [ValidateSet('android')]
    [string]$Platform = 'android'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$packages = (Get-Content -LiteralPath "$root/.dart_tool/package_config.json" -Raw | ConvertFrom-Json).packages
$material = $packages | Where-Object name -eq 'material_ui'
$materialRoot = ([uri]$material.rootUri).LocalPath

$patchSets = @(
    @{
        Directory = $env:FLUTTER_ROOT
        Files = @(
            'modal_barrier.patch', 'text_selection.patch', 'image_anim.patch',
            'layout_builder.patch', 'navigation_drawer.patch', 'popup_menu.patch',
            'fab.patch', 'null_safety_for_selectable_region.patch',
            'selectable_region.patch', 'editable_text.patch', 'text_field.patch',
            'scroll_position.patch', 'scrollable.patch', 'scrollable_gesture.patch',
            'draggable_scrollable_sheet.patch', 'scaffold.patch', 'text.patch',
            'text_painter.patch', 'sliver.patch', 'refresh_indicator.patch',
            'double_tap_gesture.patch', 'media_query.patch', 'bottom_sheet_android.patch',
            'scroll_view.patch', 'navigator.patch'
        )
    },
    @{
        Directory = $materialRoot
        Files = @(
            'material/modal_barrier_material.patch', 'material/navigation_drawer.patch',
            'material/popup_menu.patch', 'material/fab.patch', 'material/text_field.patch',
            'material/scaffold.patch', 'material/refresh_indicator.patch',
            'material/tabs.patch', 'material/advanced_materials.patch',
            'material/bottom_sheet_android.patch'
        )
    }
)

foreach ($set in $patchSets) {
    foreach ($file in $set.Files) {
        $patch = Join-Path $PSScriptRoot $file
        git -C $set.Directory apply --ignore-space-change --reverse --check $patch 2>$null
        if ($LASTEXITCODE -eq 0) { continue }
        git -C $set.Directory apply --ignore-space-change $patch
        if ($LASTEXITCODE -ne 0) { throw "Android build patch failed: $file" }
        Write-Host "Applied $file"
    }
}

& "$PSScriptRoot/apply_layered_transition.ps1"
& "$PSScriptRoot/apply_video_first_frame.ps1"
& "$PSScriptRoot/apply_webview_renderer_fix.ps1"
& "$PSScriptRoot/apply_storage_optimization.ps1"
