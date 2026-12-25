# Opens the window on a Windows runner in every theme and both languages, without starting a run.
# Finds errors that only show when WPF loads the XAML. Needs: pwsh -STA
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
Import-Module (Join-Path $root 'Module/FasterWhisperStandaloneGui.psd1') -Force
. (Join-Path $root 'UI/Text.ps1')
. (Join-Path $root 'UI/Platform.ps1')
. (Join-Path $root 'UI/Controller.ps1')

# The loop replaces this function, so run the real one first
if ((Get-ThemeName) -notin 'Light', 'Dark', 'HighContrast') { throw 'Unknown theme.' }

foreach ($theme in 'Light', 'Dark', 'HighContrast') {
    foreach ($culture in 'en-US', 'de-DE') {
        function Get-ThemeName { return $theme }
        $script:App = New-AppState -Root $root -Culture ([cultureinfo]$culture)
        $script:Ui = New-MainWindow
        $script:App.Timer = New-UiTimer
        Initialize-Window
        $script:Ui.Window.Show()
        Set-Band -State 'Ready' -Title 'Test' -Buttons 'StartButton'
        $script:Ui.Advanced.IsExpanded = $true
        $script:Ui.QualityBox.IsDropDownOpen = $true
        Set-InkLine $true
        # Lets layout, bindings and templates run
        $script:Ui.Window.Dispatcher.Invoke([action] { }, [System.Windows.Threading.DispatcherPriority]::ApplicationIdle)
        if ($script:Ui.StartButton.ActualHeight -lt 32) { throw "The window was not laid out ($theme, $culture)." }
        $script:Ui.Window.Close()
        "OK: $theme, $culture"
    }
}
