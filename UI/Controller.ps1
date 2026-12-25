# What the window does. $script:App holds the state, $script:Ui the window and its named controls.
# Every handler runs on the window's thread. Nothing here creates WPF objects (see Platform.ps1).

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
    Justification = 'These functions change the window, not the system; -WhatIf has no meaning here.')]
param()

$script:EnginePage = 'https://github.com/Purfview/whisper-standalone-win/releases/tag/Faster-Whisper-XXL'
$script:ProjectPage = 'https://github.com/sebastianspicker/faster-whisper-standalone-GUI'

<#
.SYNOPSIS
    Creates the state of one session.
#>
function New-AppState {
    param([Parameter(Mandatory)][string]$Root, [Parameter(Mandatory)][cultureinfo]$Culture)

    $issues = [System.Collections.Generic.List[object]]::new()
    $configPath = Join-Path $Root 'run_faster_whisper_xxl.config.json'
    return @{
        Root         = $Root
        Culture      = $Culture
        Strings      = Import-InterfaceText -Path (Join-Path $Root 'UI') -Culture $Culture
        ConfigPath   = $configPath
        Config       = Get-FasterWhisperGuiConfig -ConfigPath $configPath -IssueList $issues
        ConfigIssues = $issues
        Catalog      = Get-FasterWhisperOptionCatalog
        Defaults     = Get-FasterWhisperGuiDefaultConfig
        Summaries    = [System.Collections.Generic.List[object]]::new()
        Timer        = $null
        State        = ''
        Loading      = $true
        InputFile    = $null
        Folder       = $null    # chosen by the user, used when "another folder" is selected
        Engine       = $null    # result of Get-FasterWhisperEngineStatus
        EngineOk     = $false   # the user confirmed a custom engine; asked once per session
        Run          = $null    # the active run
        LastRun      = $null    # the finished run whose result is shown
        Stopping     = $false
        CloseAfter   = $false   # close the window as soon as the engine has stopped
        ClockText    = ''
    }
}

function Set-Visible {
    param([Parameter(Mandatory)]$Control, [Parameter(Mandatory)][bool]$Visible)
    $Control.Visibility = $Visible ? 'Visible' : 'Collapsed'
}

function Set-FieldMessage {
    param([Parameter(Mandatory)]$Control, [string]$Text)
    $Control.Text = $Text
    Set-Visible $Control ([bool]$Text)
}

function Get-Selected {
    param([Parameter(Mandatory)]$Box)
    return $Box.SelectedItem.Value
}

function Set-Selected {
    param([Parameter(Mandatory)]$Box, [AllowEmptyString()][string]$Value)
    foreach ($item in $Box.ItemsSource) {
        if ($item.Value -eq $Value) { $Box.SelectedItem = $item }
    }
}

<#
.SYNOPSIS
    Shows a state in the band at the bottom: icon, text and the buttons that make sense now.
#>
function Set-Band {
    param(
        [Parameter(Mandatory)][string]$State,
        [string]$Title,
        [string[]]$Lines,
        [string]$Icon,
        # Names of the visible buttons; the first one answers Enter and gets the focus with -Focus
        [string[]]$Buttons,
        [switch]$Focus
    )

    $script:App.State = $State
    $ui = $script:Ui
    $running = $State -in 'Running', 'Stopping'

    foreach ($name in 'StartButton', 'StopButton', 'NewButton', 'ShowButton', 'OpenButton', 'RetryButton', 'RecheckButton', 'AppFolderButton', 'DownloadButton') {
        Set-Visible $ui[$name] ($name -in $Buttons)
        # Enter must never stop a run
        $ui[$name].IsDefault = $name -eq @($Buttons)[0] -and -not $running
    }
    Set-Visible $ui.BandButtons (@($Buttons).Where({ $_ -notin 'StartButton', 'StopButton' }).Count -gt 0)

    Set-BandIcon $Icon
    Set-Visible $ui.BandIcon ([bool]$Icon)
    Set-Visible $ui.BandTime $running
    $ui.BandTitle.Text = $Title
    Set-Visible $ui.BandTitle ([bool]$Title)
    $ui.BandText.Text = @($Lines).Where({ $_ }) -join "`n"
    Set-Visible $ui.BandText ([bool]$ui.BandText.Text)

    $missing = $State -eq 'EngineMissing'
    Set-Visible $ui.FormPanel (-not $missing)
    Set-Visible $ui.EnginePanel $missing
    $ui.SettingsPanel.IsEnabled = -not $running
    $ui.FileButton.IsEnabled = -not $running

    $ui.Window.Title = switch ($State) {
        { $_ -in 'Running', 'Stopping' } { Get-Text 'app.title.running' }
        { $_ -in 'Done', 'Warning' } { Get-Text 'app.title.done' }
        { $_ -in 'Failed', 'NoTranscript', 'EngineMissing' } { Get-Text 'app.title.problem' }
        default { Get-Text 'app.name' }
    }
    $ui.Window.TaskbarItemInfo.ProgressState = $running ? 'Indeterminate' : ($State -in 'Failed', 'NoTranscript' ? 'Error' : 'None')
    $ui.Window.TaskbarItemInfo.ProgressValue = 1

    if ($Title) { Send-Announcement }
    if ($Focus) { [void]$ui[$Buttons[0]].Focus() }
}

function Update-Engine {
    $app = $script:App
    $app.Engine = Get-FasterWhisperEngineStatus -ExecutablePath $app.Config.ExecutablePath -ApplicationDirectory $app.Root `
        -Model (Get-Selected $script:Ui.QualityBox) -Confirmed:$app.EngineOk
}

<#
.SYNOPSIS
    Looks up the engine again and shows the matching idle state: engine missing, empty or ready.
#>
function Show-Idle {
    $app = $script:App
    $app.LastRun = $null
    Update-Engine

    if ($app.Engine.State -eq 'Missing') { Show-EngineMissing; return }
    if (-not $app.InputFile) {
        Set-Band -State 'Empty' -Title (Get-Text 'state.empty') -Lines (Get-Text 'privacy.note') -Buttons 'StartButton'
        return
    }
    $line = if ($app.Engine.ModelReady -eq $false) {
        Get-Text 'model.first' (Get-Text "model.size.$(Get-Selected $script:Ui.QualityBox)")
    }
    else { Get-Text 'state.ready.long' }
    Set-Band -State 'Ready' -Title (Get-Text 'state.ready') -Lines $line -Buttons 'StartButton'
}

function Show-EngineMissing {
    param([string]$Title)

    $path = $script:App.Config.ExecutablePath
    $script:Ui.EngineBody.Text = $path -ne $script:App.Defaults.ExecutablePath ? (Get-Text 'engine.missing.custom' $path) : (Get-Text 'engine.missing.body')
    Set-Band -State 'EngineMissing' -Title $Title -Buttons 'DownloadButton', 'AppFolderButton', 'RecheckButton'
}

function Get-OutputFolder {
    if ((Get-Selected $script:Ui.SaveBox) -eq 'other') { return $script:App.Folder }
    if ($script:App.InputFile) { return [System.IO.Path]::GetDirectoryName($script:App.InputFile) }
}

<#
.SYNOPSIS
    Brings everything that depends on the settings up to date. Runs after every change.
#>
function Update-Form {
    $app = $script:App
    $ui = $script:Ui
    if ($app.Loading) { return }

    $folder = Get-OutputFolder
    Set-Visible $ui.FolderRow ((Get-Selected $ui.SaveBox) -eq 'other')
    $ui.FolderPath.Text = [string]$app.Folder

    $existing = if ($app.InputFile -and $folder) {
        Get-FasterWhisperTranscriptPath -InputFile $app.InputFile -OutputDirectory $folder -OutputFormat (Get-Selected $ui.FormatBox)
    }
    $exists = $existing -and [System.IO.File]::Exists($existing)
    Set-FieldMessage $ui.SaveMessage ($exists ? (Get-Text 'save.warn.exists' ([System.IO.Path]::GetFileName($existing))) : '')

    $translate = (Get-Selected $ui.TaskBox) -eq 'translate'
    Set-FieldMessage $ui.QualityMessage ($translate -and (Get-Selected $ui.QualityBox) -eq 'turbo' ? (Get-Text 'turbo.translate') : '')
    $ui.StartButton.Content = Get-AccessText ($translate ? 'start.button.translate' : 'start.button')

    $ui.BestOfValue.Text = $ui.BestOfSlider.Value.ToString('0', $app.Culture)
    $ui.BeamValue.Text = $ui.BeamSlider.Value.ToString('0', $app.Culture)
    $ui.PatienceValue.Text = $ui.PatienceSlider.Value.ToString('0.0', $app.Culture)
    $ui.TemperatureValue.Text = $ui.TemperatureSlider.Value.ToString('0.0', $app.Culture)

    # A closed "Advanced" must not hide a setting that changes the result
    $now = Get-FormValue
    $changed = @(
        foreach ($item in @(('Device', 'device'), ('Task', 'task'), ('BestOf', 'bestof'), ('BeamSize', 'beam'), ('Patience', 'patience'), ('Temperature', 'temperature'))) {
            if ($now[$item[0]] -ne $app.Defaults.($item[0])) { Get-Text "$($item[1]).label" }
        }
    )
    $ui.AdvancedChanged.Text = $changed ? (Get-Text 'adv.changed' ($changed -join ', ')) : ''
    Set-AccessibleName $ui.Advanced ("$(Get-Text 'adv.header') $($ui.AdvancedChanged.Text)".Trim())
}

# A setting changed: whatever the band says about the last run no longer describes the next one
function Invoke-SettingChanged {
    if ($script:App.Loading -or $script:App.Run) { return }
    Update-Form
    Show-Idle
}

function Get-FormValue {
    $ui = $script:Ui
    return @{
        Device      = Get-Selected $ui.DeviceBox
        Language    = Get-Selected $ui.LanguageBox
        Model       = Get-Selected $ui.QualityBox
        OutputFormat = Get-Selected $ui.FormatBox
        Task        = Get-Selected $ui.TaskBox
        BestOf      = [int]$ui.BestOfSlider.Value
        BeamSize    = [int]$ui.BeamSlider.Value
        # A slider can return 1.2000000000000002
        Patience    = [Math]::Round([double]$ui.PatienceSlider.Value, 1)
        Temperature = [Math]::Round([double]$ui.TemperatureSlider.Value, 1)
        PlaySound   = [bool]$ui.SoundBox.IsChecked
    }
}

function Set-AdvancedValue {
    param([Parameter(Mandatory)]$Values)

    $ui = $script:Ui
    Set-Selected $ui.DeviceBox $Values.Device
    Set-Selected $ui.TaskBox $Values.Task
    $ui.BestOfSlider.Value = $Values.BestOf
    $ui.BeamSlider.Value = $Values.BeamSize
    $ui.PatienceSlider.Value = $Values.Patience
    $ui.TemperatureSlider.Value = $Values.Temperature
    $ui.SoundBox.IsChecked = $Values.PlayConfirmationSound
}

<#
.SYNOPSIS
    Takes over a dropped or chosen recording. Several files, folders and missing files are refused.
#>
function Set-InputFile {
    param([AllowEmptyCollection()][string[]]$Path)

    if ($script:App.Run -or -not $Path) { return }
    $problem = if ($Path.Count -gt 1) { Get-Text 'file.err.many' }
    elseif ([System.IO.Directory]::Exists($Path[0])) { Get-Text 'file.err.folder' }
    elseif (-not [System.IO.File]::Exists($Path[0])) { Get-Text 'file.err.missing' $Path[0] }
    if ($problem) {
        Set-FieldMessage $script:Ui.FileMessage $problem
        return
    }

    $script:App.InputFile = [System.IO.Path]::GetFullPath($Path[0])
    Show-InputFile
    Update-Form
    Show-Idle
}

function Show-InputFile {
    $ui = $script:Ui
    $path = $script:App.InputFile
    if ($path) {
        $file = [System.IO.FileInfo]::new($path)
        $ui.FileTitle.Text = $file.Name
        $ui.FileDetail.Text = "$($file.DirectoryName) ($(Format-FileSize $file.Length))"
        Set-FieldMessage $ui.FileMessage ((Test-MediaFile $path) ? '' : (Get-Text 'file.warn.type'))
        $ui.FileTitle.ToolTip = $path
    }
    else {
        $ui.FileTitle.Text = Get-Text 'file.drop'
        $ui.FileDetail.Text = Get-Text 'file.help'
        Set-FieldMessage $ui.FileMessage ''
        $ui.FileTitle.ToolTip = $null
    }
    $ui.FileButton.Content = Get-AccessText ($path ? 'file.change' : 'file.choose')
}

function Invoke-ChooseFile {
    $path = Select-InputFile
    if ($path) { Set-InputFile $path }
}

function Invoke-ChooseFolder {
    $path = Select-OutputFolder
    if (-not $path) { return }
    $script:App.Folder = $path
    Invoke-SettingChanged
}

<#
.SYNOPSIS
    Starts a run, or explains what is missing.
#>
function Invoke-Start {
    $app = $script:App
    $ui = $script:Ui
    if ($app.Run) { return }

    if (-not $app.InputFile) {
        Set-Band -State 'Empty' -Title (Get-Text 'file.err.none') -Lines (Get-Text 'privacy.note') -Buttons 'StartButton'
        [void]$ui.FileButton.Focus()
        return
    }
    $folder = Get-OutputFolder
    if (-not $folder) {
        Set-FieldMessage $ui.SaveMessage (Get-Text 'save.err.none')
        [void]$ui.FolderButton.Focus()
        return
    }

    $values = Get-FormValue
    $request = [pscustomobject]($values + @{ InputFile = $app.InputFile; OutputDirectory = $folder; UseInputDirectoryAsOutput = $false })

    # The questions below run a message loop; without this a second click could start a second run
    $ui.StartButton.IsEnabled = $false
    $ui.RetryButton.IsEnabled = $false
    try {
        $run = Initialize-FasterWhisperRun -Request $request -ExecutablePath $app.Config.ExecutablePath -ApplicationDirectory $app.Root `
            -ConfirmExecutable { Confirm-Engine } -ConfirmOverwrite { param($File) Confirm-Overwrite $File }
        if ($run.Failure -or -not (Invoke-FasterWhisperRun -Run $run)) {
            $app.Summaries.Add($run.Summary)
            # A disabled button cannot take the focus back from the question
            $ui.StartButton.IsEnabled = $true
            $ui.RetryButton.IsEnabled = $true
            Show-StartFailure $run
            return
        }
    }
    finally {
        $ui.StartButton.IsEnabled = $true
        $ui.RetryButton.IsEnabled = $true
    }

    $app.Run = $run
    $app.Stopping = $false
    $ui.StopButton.IsEnabled = $true
    Set-KeepAwake $true
    Update-Engine
    $title = Get-Text ($values.Task -eq 'translate' ? 'run.title.translate' : 'run.title') ([System.IO.Path]::GetFileName($app.InputFile))
    $first = $app.Engine.ModelReady -eq $false ? (Get-Text 'run.first') : $null
    Set-Band -State 'Running' -Title $title -Lines $first, (Get-Text 'run.nopercent'), (Get-Text 'run.awake'), (Get-Text 'run.console') -Buttons 'StopButton' -Focus
    Update-Clock
    Set-InkLine $true
    $app.Timer.Start()
}

function Confirm-Engine {
    $app = $script:App
    if (-not $app.EngineOk) {
        $answer = Show-Question -Title (Get-Text 'custom.title') -Body (Get-Text 'custom.body') -Detail (Get-Text 'custom.path' $app.Config.ExecutablePath) -Buttons @(
            @{ Id = 'use'; Text = Get-Text 'custom.accept' }
            @{ Id = 'no'; Text = Get-Text 'custom.decline' }
        )
        $app.EngineOk = $answer -eq 'use'
    }
    return $app.EngineOk
}

function Confirm-Overwrite {
    param([Parameter(Mandatory)][string]$File)
    $answer = Show-Question -Title (Get-Text 'overwrite.title') -Body (Get-Text 'overwrite.body') -Detail $File -Buttons @(
        @{ Id = 'replace'; Text = Get-Text 'overwrite.replace' }
        @{ Id = 'keep'; Text = Get-Text 'overwrite.keep' }
    )
    return $answer -eq 'replace'
}

<#
.SYNOPSIS
    Explains why a run did not start. Failure.Code comes from the module and is never translated.
#>
function Show-StartFailure {
    param([Parameter(Mandatory)]$Run)

    $ui = $script:Ui
    $failure = $Run.Failure
    $file = [System.IO.Path]::GetFileName($script:App.InputFile)
    switch ($failure.Code) {
        'EngineNotFound' { Show-EngineMissing }
        'EngineDeclined' { Set-Band -State 'Ready' -Icon 'Warning' -Title (Get-Text 'custom.declined') -Buttons 'StartButton' -Focus }
        'TranscriptExists' {
            Set-Band -State 'Ready' -Icon 'Warning' -Title (Get-Text 'overwrite.kept') -Lines (Get-Text 'overwrite.kept.hint') -Buttons 'StartButton' -Focus
        }
        'TurboCannotTranslate' {
            Set-Band -State 'Ready' -Icon 'Warning' -Title (Get-Text 'turbo.translate') -Buttons 'StartButton'
            [void]$ui.QualityBox.Focus()
        }
        'OutputNotWritable' {
            Set-Band -State 'Failed' -Icon 'Error' -Title (Get-Text 'save.err.access') -Lines $Run.Summary.OutputDirectory -Buttons 'RetryButton'
            [void]$ui.SaveBox.Focus()
        }
        'InputNotFound' {
            Set-Band -State 'Failed' -Icon 'Error' -Title (Get-Text 'file.err.missing' $file) -Buttons 'RetryButton'
            [void]$ui.FileButton.Focus()
        }
        'InputNotAllowed' {
            Set-Band -State 'Failed' -Icon 'Error' -Title (Get-Text 'file.err.list') -Buttons 'RetryButton'
            [void]$ui.FileButton.Focus()
        }
        'EngineNotAllowed' {
            Set-Band -State 'Failed' -Icon 'Error' -Title (Get-Text 'engine.err.type' $Run.Summary.Executable) -Buttons 'RetryButton'
        }
        'EngineStartFailed' {
            Set-Band -State 'Failed' -Icon 'Error' -Title (Get-Text 'engine.err.start') -Lines $failure.Message -Buttons 'RetryButton'
        }
        default { Set-Band -State 'Failed' -Icon 'Error' -Title (Get-Text 'fail.unexpected') -Lines $failure.Message -Buttons 'RetryButton' }
    }
}

function Update-Clock {
    $text = Format-Elapsed ([datetime]::UtcNow - $script:App.Run.Summary.StartTime.ToUniversalTime())
    if ($text -eq $script:App.ClockText) { return }
    $script:App.ClockText = $text
    $script:Ui.BandTime.Text = $text
    Set-AccessibleName $script:Ui.BandTime (Get-Text 'sr.time' $text)
}

# Runs four times a second while a run is active, also while a dialog is open
function Invoke-Tick {
    $app = $script:App
    if (-not $app.Run) { $app.Timer.Stop(); return }
    if (-not $app.Run.Process.HasExited) {
        if (-not $app.Stopping) { Update-Clock }
        return
    }

    $app.Timer.Stop()
    $run = $app.Run
    try {
        $app.Summaries.Add((Complete-FasterWhisperRun -Run $run -ExitCode $run.Process.ExitCode -StoppedByUser:$app.Stopping))
    }
    finally {
        $app.Run = $null
        $app.Stopping = $false
        Set-KeepAwake $false
        Set-InkLine $false
    }
    if ($app.CloseAfter) {
        $script:Ui.Window.Close()
        return
    }
    $app.LastRun = $run
    Update-Form
    Show-Result $run
    Request-Attention
}

function Show-Result {
    param([Parameter(Mandatory)]$Run)

    $summary = $Run.Summary
    $file = [System.IO.Path]::GetFileName($Run.TranscriptFile)
    $code = Format-ExitCode ([int]$summary.ExitCode)
    # Only take the focus when no dialog is open
    $focus = @{ Focus = $script:Ui.Window.IsActive }
    $script:Ui.ShowButton.Content = Get-AccessText ($summary.Succeeded ? 'result.folder' : 'result.folder.open')

    switch ($Run.Outcome) {
        'Completed' {
            Set-Band -State 'Done' -Icon 'Success' -Title (Get-Text 'done.title') -Buttons 'OpenButton', 'ShowButton', 'NewButton' @focus `
                -Lines (Get-Text 'done.body' $file $summary.OutputDirectory), (Get-Text 'done.check')
        }
        'CompletedWithWarning' {
            Set-Band -State 'Warning' -Icon 'Warning' -Title (Get-Text 'warn.title') -Buttons 'OpenButton', 'ShowButton', 'NewButton' @focus `
                -Lines (Get-Text 'warn.body' $file $code)
        }
        'NoTranscript' {
            Set-Band -State 'NoTranscript' -Icon 'Warning' -Title (Get-Text 'nofile.title') -Buttons 'RetryButton', 'ShowButton', 'NewButton' @focus `
                -Lines (Get-Text 'nofile.body' $summary.OutputDirectory), (Get-Text 'nofile.hint')
        }
        'Stopped' {
            Set-Band -State 'Stopped' -Icon 'Stopped' -Title (Get-Text 'stopped.title') -Buttons 'RetryButton', 'NewButton' @focus `
                -Lines (Get-Text 'stopped.body')
        }
        default {
            $hint = if ($summary.Device -eq 'cuda') { 'cuda' }
            elseif ($script:App.Engine.ModelReady -eq $false) { 'first' }
            elseif ($summary.Model -like 'large*') { 'large' }
            else { 'general' }
            Set-Band -State 'Failed' -Icon 'Error' -Title (Get-Text 'fail.title') -Buttons 'RetryButton', 'NewButton' @focus `
                -Lines (Get-Text 'fail.body'), (Get-Text "fail.hint.$hint"), (Get-Text 'fail.code' $code)
        }
    }
}

function Invoke-Stop {
    $answer = Show-Question -Title (Get-Text 'stop.title') -Body (Get-Text 'stop.body') -Buttons @(
        @{ Id = 'stop'; Text = Get-Text 'stop.confirm' }
        @{ Id = 'keep'; Text = Get-Text 'stop.cancel' }
    )
    # The run may have finished while the question was open
    if ($answer -eq 'stop' -and $script:App.Run) { Stop-Run }
}

function Stop-Run {
    $app = $script:App
    # Set first: the process can be gone before Kill returns
    $app.Stopping = $true
    try {
        # The whole tree, so helper programs of the engine stop too
        $app.Run.Process.Kill($true)
        Set-Band -State 'Stopping' -Title (Get-Text 'stop.busy') -Buttons 'StopButton'
        $script:Ui.StopButton.IsEnabled = $false
    }
    catch {
        if ($app.Run.Process.HasExited) { return }
        # Keep window and run: closing now would leave the engine running unseen
        $app.Stopping = $false
        $app.CloseAfter = $false
        $script:Ui.BandText.Text = Get-Text 'stop.failed' $_.Exception.Message
        Set-Visible $script:Ui.BandText $true
    }
}

function Invoke-Closing {
    param([Parameter(Mandatory)]$Details)

    $app = $script:App
    if (-not $app.Run) { return }
    # The window closes itself once the engine has stopped (Invoke-Tick)
    $Details.Cancel = $true
    if ($app.Stopping) { $app.CloseAfter = $true; return }

    $answer = Show-Question -Title (Get-Text 'close.title') -Body (Get-Text 'close.body') -Buttons @(
        @{ Id = 'stop'; Text = Get-Text 'close.stop' }
        @{ Id = 'stay'; Text = Get-Text 'close.stay' }
    )
    if ($answer -ne 'stop') { return }
    if (-not $app.Run) { $Details.Cancel = $false; return }
    $app.CloseAfter = $true
    Stop-Run
}

function Invoke-OpenResult {
    $path = $script:App.LastRun.TranscriptFile
    try { Open-TextFile $path }
    catch { $script:Ui.BandText.Text = Get-Text 'result.open.err' $path }
}

function Invoke-ShowResult {
    $run = $script:App.LastRun
    try {
        if ($run.Summary.Succeeded -and [System.IO.File]::Exists($run.TranscriptFile)) { Open-Folder $run.TranscriptFile -Select }
        else { Open-Folder $run.Summary.OutputDirectory }
    }
    catch { $script:Ui.BandText.Text = Get-Text 'result.open.err' $run.Summary.OutputDirectory }
}

function Invoke-NewRecording {
    $script:App.InputFile = $null
    Show-InputFile
    Update-Form
    Show-Idle
    [void]$script:Ui.FileButton.Focus()
}

function Invoke-Recheck {
    # The user may have corrected the path in the settings file
    $app = $script:App
    $path = (Get-FasterWhisperGuiConfig -ConfigPath $app.ConfigPath).ExecutablePath
    if ($path -ne $app.Config.ExecutablePath) {
        $app.Config.ExecutablePath = $path
        $app.EngineOk = $false
    }
    Show-Idle
    if ($app.State -eq 'EngineMissing') { Show-EngineMissing -Title (Get-Text 'engine.stillmissing') }
}

function Show-Help {
    $version = (Get-Module FasterWhisperStandaloneGui).Version
    $answer = Show-Question -Title (Get-Text 'app.name') -Body (Get-Text 'help.body') -Detail (Get-Text 'help.detail' $version) -Buttons @(
        @{ Id = 'project'; Text = Get-Text 'help.project' }
        @{ Id = 'engine'; Text = Get-Text 'help.enginepage' }
        @{ Id = 'close'; Text = Get-Text 'help.close' }
    )
    if ($answer -eq 'project') { Open-WebPage $script:ProjectPage }
    if ($answer -eq 'engine') { Open-WebPage $script:EnginePage }
}

function Show-ConfigNotice {
    $issues = $script:App.ConfigIssues
    if ($issues.Count -eq 0) { return }
    $script:Ui.NoticeText.Text = if ($issues[0].Kind -eq 'File') { Get-Text 'config.err.file' }
    else { Get-Text 'config.err.values' (($issues.Key | Select-Object -Unique) -join ', ') }
    Set-Visible $script:Ui.Notice $true
}

function Invoke-Drag {
    param([Parameter(Mandatory)]$Details)
    # Handled: text fields would refuse the file otherwise
    $Details.Handled = $true
    $ok = -not $script:App.Run -and $script:App.State -ne 'EngineMissing' -and $Details.Data.GetDataPresent('FileDrop')
    $Details.Effects = $ok ? 'Copy' : 'None'
    if ($ok) {
        Set-DropLook $true
        $script:Ui.FileTitle.Text = Get-Text 'file.drop.active'
    }
}

function Invoke-DragEnd {
    Set-DropLook $false
    Show-InputFile
}

function Invoke-Drop {
    param([Parameter(Mandatory)]$Details)
    $Details.Handled = $true
    Invoke-DragEnd
    if ($script:App.State -ne 'EngineMissing' -and $Details.Data.GetDataPresent('FileDrop')) {
        Set-InputFile @($Details.Data.GetData('FileDrop'))
    }
}

# Last resort for errors in a handler: say so instead of failing silently
function Show-UnexpectedError {
    param([Parameter(Mandatory)][string]$Message)
    if ($script:App.Run) {
        $script:Ui.BandText.Text = $Message
        return
    }
    Set-Band -State 'Failed' -Icon 'Error' -Title (Get-Text 'fail.unexpected') -Lines $Message -Buttons 'RetryButton'
}

<#
.SYNOPSIS
    Fills the window with text and the configured values and connects its events.
#>
function Initialize-Window {
    $app = $script:App
    $ui = $script:Ui

    # Text
    foreach ($pair in @(
            ('HelpButton', 'help.label'), ('FolderButton', 'save.choose'), ('ResetButton', 'adv.reset'), ('SoundBox', 'sound.label'),
            ('LanguageLabel', 'lang.label'), ('QualityLabel', 'quality.label'), ('FormatLabel', 'format.label'), ('SaveLabel', 'save.label'),
            ('DeviceLabel', 'device.label'), ('TaskLabel', 'task.label'), ('BestOfLabel', 'bestof.label'), ('BeamLabel', 'beam.label'),
            ('PatienceLabel', 'patience.label'), ('TemperatureLabel', 'temperature.label'), ('StopButton', 'stop.button'),
            ('NewButton', 'result.next'), ('OpenButton', 'result.open'), ('RetryButton', 'result.retry'), ('ShowButton', 'result.folder'),
            ('RecheckButton', 'engine.recheck'), ('AppFolderButton', 'engine.folder'), ('DownloadButton', 'engine.download'),
            ('NoticeShow', 'config.open'), ('NoticeDismiss', 'notice.dismiss'))) {
        $ui[$pair[0]].Content = Get-AccessText $pair[1]
    }
    $ui.AdvancedTitle.Text = Get-AccessText 'adv.header'
    $ui.EngineTitle.Text = Get-Text 'engine.missing.title'
    $ui.EngineStep1.Text = Get-Text 'engine.missing.step1'
    $ui.EngineStep2.Text = Get-Text 'engine.missing.step2'
    $ui.EngineStep3.Text = Get-Text 'engine.missing.step3'
    $ui.LanguageBox.ToolTip = Get-Text 'lang.help'
    Set-AccessibleName $ui.LanguageBox (Get-Text 'lang.label') (Get-Text 'lang.help')
    Set-AccessibleName $ui.FolderPath (Get-Text 'sr.savepath')
    Set-AccessibleName $ui.InkLine (Get-Text 'sr.progress')
    foreach ($pair in @(('BestOf', 'bestof'), ('Beam', 'beam'), ('Patience', 'patience'), ('Temperature', 'temperature'))) {
        $slider = $ui["$($pair[0])Slider"]
        $slider.ToolTip = Get-Text "$($pair[1]).help"
        Set-AccessibleName $slider (Get-Text "$($pair[1]).label") $slider.ToolTip
    }

    # Choices and configured values
    $ui.LanguageBox.ItemsSource = @(Get-LanguageChoice $app.Catalog.Languages)
    $ui.QualityBox.ItemsSource = @(Get-Choice 'quality' $app.Catalog.Models)
    $ui.FormatBox.ItemsSource = @(Get-Choice 'format' $app.Catalog.Formats)
    $ui.SaveBox.ItemsSource = @(Get-Choice 'save' 'same', 'other')
    $ui.DeviceBox.ItemsSource = @(Get-Choice 'device' $app.Catalog.Devices)
    $ui.TaskBox.ItemsSource = @(Get-Choice 'task' $app.Catalog.Tasks)
    Set-Selected $ui.LanguageBox $app.Config.Language
    Set-Selected $ui.QualityBox $app.Config.Model
    Set-Selected $ui.FormatBox $app.Config.OutputFormat
    Set-Selected $ui.SaveBox ($app.Config.UseInputDirectoryAsOutput ? 'same' : 'other')
    Set-AdvancedValue $app.Config

    # Events
    foreach ($box in 'LanguageBox', 'QualityBox', 'FormatBox', 'SaveBox', 'DeviceBox', 'TaskBox') { $ui[$box].add_SelectionChanged({ Invoke-SettingChanged }) }
    foreach ($slider in 'BestOfSlider', 'BeamSlider', 'PatienceSlider', 'TemperatureSlider') { $ui[$slider].add_ValueChanged({ Invoke-SettingChanged }) }
    $ui.FileButton.add_Click({ Invoke-ChooseFile })
    $ui.FolderButton.add_Click({ Invoke-ChooseFolder })
    $ui.ResetButton.add_Click({ Set-AdvancedValue $script:App.Defaults })
    $ui.StartButton.add_Click({ Invoke-Start })
    $ui.RetryButton.add_Click({ Invoke-Start })
    $ui.StopButton.add_Click({ Invoke-Stop })
    $ui.NewButton.add_Click({ Invoke-NewRecording })
    $ui.OpenButton.add_Click({ Invoke-OpenResult })
    $ui.ShowButton.add_Click({ Invoke-ShowResult })
    $ui.RecheckButton.add_Click({ Invoke-Recheck })
    $ui.AppFolderButton.add_Click({ Open-Folder $script:App.Root })
    $ui.DownloadButton.add_Click({ Open-WebPage $script:EnginePage })
    $ui.HelpButton.add_Click({ Show-Help })
    $ui.NoticeShow.add_Click({ Open-Folder $script:App.ConfigPath -Select })
    $ui.NoticeDismiss.add_Click({ Set-Visible $script:Ui.Notice $false })
    # Also on enter: moving between two controls raises a leave event first, which would flicker
    $ui.Window.add_PreviewDragEnter({ param($source, $e) $null = $source; Invoke-Drag $e })
    $ui.Window.add_PreviewDragOver({ param($source, $e) $null = $source; Invoke-Drag $e })
    $ui.Window.add_PreviewDragLeave({ Invoke-DragEnd })
    $ui.Window.add_PreviewDrop({ param($source, $e) $null = $source; Invoke-Drop $e })
    $ui.Window.add_Closing({ param($source, $e) $null = $source; Invoke-Closing $e })
    # Windows may have switched between light, dark and high contrast in the meantime
    $ui.Window.add_Activated({ Set-Theme $script:Ui.Window })
    $ui.Advanced.add_Expanded({ $script:Ui.DeviceBox.BringIntoView() })
    $ui.InkTrack.add_SizeChanged({ if ($script:App.Run) { Set-InkLine $true } })
    $app.Timer.add_Tick({ Invoke-Tick })

    $app.Loading = $false
    Show-ConfigNotice
    Show-InputFile
    Update-Form
    Show-Idle
}
