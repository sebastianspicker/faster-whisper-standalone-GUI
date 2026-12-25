<#
.SYNOPSIS
    Opens Mitschrift, a window that turns recordings into text with Faster-Whisper-XXL.

.DESCRIPTION
    Choose a recording and start; the external program faster-whisper-xxl.exe writes the transcript.
    When the window closes, the script writes one summary object per attempted run to the pipeline,
    including runs that were rejected before the engine started.

.INPUTS
    None. You cannot pipe input into this script.

.OUTPUTS
    System.Management.Automation.PSCustomObject
    One object per attempted run with these properties:

    - InputFile: Full path of the recording.
    - OutputDirectory: Folder of the transcript.
    - Device: "cpu" or "cuda".
    - Language: Whisper language code in lower case; empty for automatic detection.
    - Model: base, medium, turbo, large-v2 or large-v3.
    - OutputFormat: txt, srt or vtt.
    - Task: "transcribe" or "translate".
    - BestOf, BeamSize: Integers.
    - Patience, Temperature: Decimals.
    - PlaySound: Whether the engine beeps when it has finished.
    - ShowCliProgress: Always true. The engine shows a progress bar in the console; without it, it
      would print the transcript there.
    - Executable: Full path of the engine, or the configured value if it was not found.
    - StartTime, EndTime: Local time.
    - DurationSeconds: Run time in seconds.
    - ExitCode: Exit code of the engine; empty if it was not started.
    - Succeeded: Whether the engine wrote a new transcript. The exit code alone is not reliable.
    - ErrorMessage: What went wrong. Can also be set when Succeeded is true, if the engine reported a
      problem after it had written the transcript.

.EXAMPLE
    PS> .\run_faster_whisper_xxl.ps1

    Opens the window.

.EXAMPLE
    PS> .\run_faster_whisper_xxl.ps1 | Export-Csv -NoTypeInformation -Path .\transcription-runs.csv -Append

    Opens the window and adds its runs to a CSV log.

.EXAMPLE
    PS> .\run_faster_whisper_xxl.ps1 | Where-Object { -not $_.Succeeded } | Format-List *

    Opens the window and lists the runs that failed.

.NOTES
    Defaults for the window can be set in run_faster_whisper_xxl.config.json next to this script; see
    README.md.
#>
[CmdletBinding()]
param()

# --- Requirements ---
# Windows PowerShell 5.1 must be able to read this file far enough to show the message, so no syntax
# of PowerShell 7 here. The newer code is in UI/ and Module/.
$problem = $null
if ($PSVersionTable.PSVersion -lt [version]'7.4') {
    $problem = "Mitschrift needs PowerShell 7.4 or later. This is version $($PSVersionTable.PSVersion).`nDownload: https://aka.ms/powershell"
}
elseif ($env:OS -ne 'Windows_NT') {
    throw 'Mitschrift only runs on Windows.'
}
elseif ($host.Runspace.ApartmentState -ne 'STA') {
    # No automatic restart: a second process could not write its summaries to this pipeline
    $problem = "Mitschrift needs an STA session. Start it with:`npwsh -STA -File `"$PSCommandPath`""
}
if ($problem) {
    # Started with a right-click, the console closes before anyone can read the error
    Add-Type -AssemblyName PresentationFramework
    [void][System.Windows.MessageBox]::Show($problem, 'Mitschrift')
    throw $problem
}

$ErrorActionPreference = 'Stop'
try {
    Import-Module -Name (Join-Path $PSScriptRoot 'Module/FasterWhisperStandaloneGui.psd1') -Force
    . (Join-Path $PSScriptRoot 'UI/Text.ps1')
    . (Join-Path $PSScriptRoot 'UI/Platform.ps1')
    . (Join-Path $PSScriptRoot 'UI/Controller.ps1')

    $script:App = New-AppState -Root $PSScriptRoot -Culture ([cultureinfo]::CurrentUICulture)
    $script:Ui = New-MainWindow
    $script:App.Timer = New-UiTimer
    Initialize-Window
}
catch {
    Add-Type -AssemblyName PresentationFramework
    [void][System.Windows.MessageBox]::Show("Mitschrift could not start. If files are missing or blocked, unblock the downloaded ZIP file and extract it again.`n`n$($_.Exception.Message)", 'Mitschrift')
    throw
}

# --- Show the window ---
$onError = {
    param($source, $e)
    $null = $source
    $e.Handled = $true
    Show-UnexpectedError $e.Exception.Message
}
$dispatcher = [System.Windows.Threading.Dispatcher]::CurrentDispatcher
$dispatcher.add_UnhandledException($onError)
try {
    [void]$script:Ui.Window.ShowDialog()
}
finally {
    $script:App.Timer.Stop()
    $dispatcher.remove_UnhandledException($onError)
    Set-KeepAwake $false
}

# The window does not close during a run. Should it happen anyway, wait so that no result is lost.
if ($script:App.Run) {
    Write-Warning 'Waiting for the running transcription to finish...'
    $script:App.Run.Process.WaitForExit()
    $script:App.Summaries.Add((Complete-FasterWhisperRun -Run $script:App.Run -ExitCode $script:App.Run.Process.ExitCode))
}

$script:App.Summaries
