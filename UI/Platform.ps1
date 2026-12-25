# Everything that needs Windows or WPF types. Controller.ps1 calls these functions and nothing else
# of WPF except properties and events of the named controls.

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
    Justification = 'These functions change the window, not the system; -WhatIf has no meaning here.')]
param()

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, UIAutomationTypes, UIAutomationProvider

if (-not ('Mitschrift.Native' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace Mitschrift {
    public static class Native {
        [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint flags);
        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr window, int attribute, ref int value, int size);
        [DllImport("user32.dll")] static extern bool FlashWindow(IntPtr window, bool invert);

        // ES_CONTINUOUS, with ES_SYSTEM_REQUIRED while a run is active. The screen may still turn off.
        public static void KeepAwake(bool on) { SetThreadExecutionState(on ? 0x80000001u : 0x80000000u); }

        // Attribute 20 is unknown to older versions of Windows 10; the title bar then stays light.
        public static void DarkTitleBar(IntPtr window, bool on) {
            int value = on ? 1 : 0;
            try { DwmSetWindowAttribute(window, 20, ref value, 4); } catch (DllNotFoundException) { }
        }
        public static void Flash(IntPtr window) { FlashWindow(window, true); }
    }
}
'@
}

# XAML can run code: load it only from the folder of this script, never from a configured path.
function Import-Xaml {
    param([Parameter(Mandatory)][string]$Name)

    $reader = [System.Xml.XmlReader]::Create((Join-Path $PSScriptRoot $Name))
    try { return [System.Windows.Markup.XamlReader]::Load($reader) } finally { $reader.Dispose() }
}

function Get-ThemeName {
    if ([System.Windows.SystemParameters]::HighContrast) { return 'HighContrast' }
    $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    # Not Get-ItemPropertyValue: it throws for a missing value even with -ErrorAction Ignore
    $light = (Get-ItemProperty -LiteralPath $key -Name AppsUseLightTheme -ErrorAction Ignore).AppsUseLightTheme
    return $light -eq 0 ? 'Dark' : 'Light'
}

function Set-Theme {
    param([Parameter(Mandatory)]$Window)

    $theme = Get-ThemeName
    # High contrast colours can change without a change of the name, so that theme is always reloaded
    if ($Window.Tag -eq $theme -and $theme -ne 'HighContrast') { return }
    $Window.Tag = $theme

    $dictionaries = $Window.Resources.MergedDictionaries
    $colors = Import-Xaml "Theme.$theme.xaml"
    if ($dictionaries.Count -eq 0) {
        $dictionaries.Add($colors)
        $dictionaries.Add((Import-Xaml 'Styles.xaml'))
    }
    else { $dictionaries[0] = $colors }

    $handle = [System.Windows.Interop.WindowInteropHelper]::new($Window).EnsureHandle()
    [Mitschrift.Native]::DarkTitleBar($handle, $theme -eq 'Dark')
}

# Returns the window and its named controls as one hashtable.
function New-MainWindow {
    $window = Import-Xaml 'MainWindow.xaml'
    $ui = @{ Window = $window }
    [xml]$source = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'MainWindow.xaml') -Raw
    foreach ($node in $source.SelectNodes('//@*[local-name()="Name" and namespace-uri()!=""]')) {
        $ui[$node.Value] = $window.FindName($node.Value) ?? $(throw "Control not found: $($node.Value)")
    }
    $window.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create([uri]::new((Join-Path $PSScriptRoot 'Assets/mitschrift.ico')))
    $window.Height = [Math]::Max($window.MinHeight, [Math]::Min($window.Height, [System.Windows.SystemParameters]::WorkArea.Height))
    Set-Theme $window
    return $ui
}

function New-UiTimer {
    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [timespan]::FromMilliseconds(250)
    return $timer
}

function Set-BandIcon {
    param([string]$Name)
    if ($Name) { $script:Ui.BandIcon.SetResourceReference([System.Windows.Controls.Control]::TemplateProperty, "Icon.$Name") }
}

# The travelling piece of ink: the only progress display, because the engine reports no percentage here.
function Set-InkLine {
    param([Parameter(Mandatory)][bool]$Running)

    $move = [System.Windows.Media.TranslateTransform]::XProperty
    $animate = $Running -and [System.Windows.SystemParameters]::ClientAreaAnimation -and -not [System.Windows.SystemParameters]::IsRemoteSession
    $script:Ui.InkLine.IsIndeterminate = $Running
    $script:Ui.InkLine.SetResourceReference([System.Windows.Controls.Control]::BackgroundProperty, ($animate ? 'Brush.Divider' : 'Brush.Logo'))
    $script:Ui.InkPiece.Visibility = $animate ? 'Visible' : 'Collapsed'
    if ($animate) {
        $animation = [System.Windows.Media.Animation.DoubleAnimation]::new(-96, $script:Ui.InkTrack.ActualWidth, [timespan]::FromSeconds(2.4))
        $animation.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
        $script:Ui.InkPiece.RenderTransform.BeginAnimation($move, $animation)
    }
    else { $script:Ui.InkPiece.RenderTransform.BeginAnimation($move, $null) }
}

function Set-DropLook {
    param([Parameter(Mandatory)][bool]$Active)

    $area = $script:Ui.FileArea
    $area.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, ($Active ? 'Brush.DropFill' : 'Brush.FileArea'))
    $area.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, ($Active ? 'Brush.Ink' : 'Brush.Border'))
    $area.BorderThickness = $Active ? 2 : 1
    $area.Padding = $Active ? '15,11' : '16,12'
}

function Set-AccessibleName {
    param([Parameter(Mandatory)]$Control, [Parameter(Mandatory)][string]$Name, [string]$Help)
    [System.Windows.Automation.AutomationProperties]::SetName($Control, $Name)
    if ($Help) { [System.Windows.Automation.AutomationProperties]::SetHelpText($Control, $Help) }
}

# WPF does not tell screen readers by itself that a live region has changed
function Send-Announcement {
    $peer = [System.Windows.Automation.Peers.UIElementAutomationPeer]::CreatePeerForElement($script:Ui.BandTitle)
    if ($peer) { $peer.RaiseAutomationEvent([System.Windows.Automation.Peers.AutomationEvents]::LiveRegionChanged) }
}

function Set-KeepAwake {
    param([Parameter(Mandatory)][bool]$On)
    [Mitschrift.Native]::KeepAwake($On)
}

# Asks for attention without taking the focus away from another program
function Request-Attention {
    if (-not $script:Ui.Window.IsActive) {
        [Mitschrift.Native]::Flash([System.Windows.Interop.WindowInteropHelper]::new($script:Ui.Window).Handle)
    }
}

function Select-InputFile {
    $dialog = [Microsoft.Win32.OpenFileDialog]::new()
    $dialog.Title = Get-Text 'file.dialog.title'
    $pattern = ($script:MediaExtensions | ForEach-Object { "*$_" }) -join ';'
    $dialog.Filter = "$(Get-Text 'file.dialog.media')|$pattern|$(Get-Text 'file.dialog.all')|*.*"
    if ($dialog.ShowDialog($script:Ui.Window)) { return $dialog.FileName }
}

function Select-OutputFolder {
    $dialog = [Microsoft.Win32.OpenFolderDialog]::new()
    $dialog.Title = Get-Text 'save.dialog.title'
    if ($dialog.ShowDialog($script:Ui.Window)) { return $dialog.FolderName }
}

<#
.SYNOPSIS
    Shows a modal question and returns the Id of the chosen button.

.DESCRIPTION
    Buttons are objects with Id and Text. The last one is the safe answer: it has the focus and also
    answers Enter, Esc and closing the dialog.
#>
function Show-Question {
    param([Parameter(Mandatory)][string]$Title, [Parameter(Mandatory)][string]$Body, [string]$Detail, [Parameter(Mandatory)][object[]]$Buttons)

    $dialog = Import-Xaml 'Dialog.xaml'
    $dialog.Owner = $script:Ui.Window
    $dialog.Title = Get-Text 'app.name'
    Set-Theme $dialog
    $dialog.FindName('Heading').Text = $Title
    $dialog.FindName('Body').Text = $Body
    $dialog.FindName('Detail').Text = $Detail
    $dialog.FindName('Detail').Visibility = $Detail ? 'Visible' : 'Collapsed'

    $answer = @{ Id = $Buttons[-1].Id }
    foreach ($item in $Buttons) {
        $button = [System.Windows.Controls.Button]::new()
        $button.Content = $item.Text
        $button.Tag = $item.Id
        $button.Margin = '0,4,8,4'
        # The handler runs while this function waits in ShowDialog, so $answer and $dialog are in reach
        $button.add_Click({ param($source) $answer.Id = $source.Tag; $dialog.Close() })
        if ($item -eq $Buttons[-1]) {
            $button.SetResourceReference([System.Windows.FrameworkElement]::StyleProperty, 'Button.Primary')
            $button.IsDefault = $true
            $button.IsCancel = $true
            [System.Windows.Input.FocusManager]::SetFocusedElement($dialog, $button)
        }
        [void]$dialog.FindName('Buttons').Children.Add($button)
    }
    [void]$dialog.ShowDialog()
    return $answer.Id
}

function Get-SystemProgram {
    param([Parameter(Mandatory)][string]$Name)
    # Full path: a bare name could pick up a file from the current folder
    return Join-Path ([Environment]::GetFolderPath('Windows')) $Name
}

function Open-TextFile {
    param([Parameter(Mandatory)][string]$Path)
    # Not the default program: for .srt that is often a video player
    $start = [System.Diagnostics.ProcessStartInfo]::new((Get-SystemProgram 'notepad.exe'))
    $start.ArgumentList.Add($Path)
    [System.Diagnostics.Process]::Start($start).Dispose()
}

function Open-Folder {
    param([Parameter(Mandatory)][string]$Path, [switch]$Select)
    # Explorer reads its own syntax, so this cannot be an argument list. A Windows path has no quotes.
    $arguments = $Select ? "/select,`"$Path`"" : "`"$Path`""
    [System.Diagnostics.Process]::Start((Get-SystemProgram 'explorer.exe'), $arguments).Dispose()
}

function Open-WebPage {
    param([Parameter(Mandatory)][string]$Url)
    if ($Url -notmatch '^https?://') { throw "Not a web address: $Url" }
    $start = [System.Diagnostics.ProcessStartInfo]::new($Url)
    $start.UseShellExecute = $true
    $process = [System.Diagnostics.Process]::Start($start)
    if ($process) { $process.Dispose() }
}
