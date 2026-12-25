<#
.SYNOPSIS
    Validates a run request and prepares the transcription engine process.

.DESCRIPTION
    Runs the validation chain (options, language, confirmation for a custom executable path,
    executable resolution and .exe check, input file, output directory, existing transcript) and, when everything passes, builds
    the ProcessStartInfo for the engine. The process is not started; call Invoke-FasterWhisperRun.
    Input file and output directory are made absolute once, so the checks, the engine arguments,
    and the summary all use the same paths. The engine runs in its own folder, not in the folder
    of the recording, where a planted helper program could be picked up.

    Side effects: the output directory is created when missing and tested with a temporary file.
    ConfirmExecutable is invoked when the configured executable path is not a bare name,
    ConfirmOverwrite when the transcript already exists.

    Every failure finalizes the summary (EndTime, DurationSeconds, ExitCode $null, Succeeded
    $false, ErrorMessage) and sets Run.Failure. Its Code is one of InvalidOption,
    TurboCannotTranslate, InvalidLanguage, EngineDeclined, EngineNotFound, EngineNotAllowed,
    InputNotFound, InputNotAllowed, OutputNotWritable and TranscriptExists. A Failure with a $null Title is silent (the user
    declined a question) and should not be shown in a dialog.

.PARAMETER Request
    Object with the properties InputFile, OutputDirectory, UseInputDirectoryAsOutput, Device,
    Language, Model, OutputFormat, Task, BestOf, BeamSize, Patience (double), Temperature
    (double) and PlaySound.

.PARAMETER ExecutablePath
    Configured engine executable (name or path). Blank selects the default engine name.

.PARAMETER ApplicationDirectory
    Directory of the application; a bare executable name is looked up here before PATH.

.PARAMETER ConfirmExecutable
    Scriptblock invoked with the security warning text as its only argument. It returns $true to
    continue; any other result cancels the run.

.PARAMETER ConfirmOverwrite
    Scriptblock invoked with the path of an existing transcript that the engine would replace. It
    returns $true to continue; any other result cancels the run. Without it, the run is cancelled.

.OUTPUTS
    System.Management.Automation.PSCustomObject (the run) with the properties Summary, Failure
    ($null or Code, Title, Message, Icon 'Warning' or 'Error'), Language (normalized language
    code), StartInfo (ProcessStartInfo, $null on failure), Process ($null until started),
    TranscriptFile (the file the engine is expected to write), PreviousWriteTime (of a transcript
    that already exists) and Outcome (set by Complete-FasterWhisperRun).

.EXAMPLE
    $run = Initialize-FasterWhisperRun -Request $request -ExecutablePath $config.ExecutablePath `
        -ApplicationDirectory $PSScriptRoot -ConfirmExecutable { param($Warning) $true }
    if (-not $run.Failure) { Invoke-FasterWhisperRun -Run $run }
#>
function Initialize-FasterWhisperRun {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [psobject]$Request,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$ExecutablePath,

        [Parameter(Mandatory)]
        [string]$ApplicationDirectory,

        [Parameter(Mandatory)]
        [scriptblock]$ConfirmExecutable,

        [Parameter()]
        [scriptblock]$ConfirmOverwrite = { $false }
    )

    $invCulture = [System.Globalization.CultureInfo]::InvariantCulture
    $patienceText = [string]::Format($invCulture, '{0:0.0}', [double]$Request.Patience)
    $temperatureText = [string]::Format($invCulture, '{0:0.0}', [double]$Request.Temperature)

    $summary = [pscustomobject]@{
        InputFile        = $Request.InputFile
        OutputDirectory  = $null
        Device           = $Request.Device
        Language         = $Request.Language
        Model            = $Request.Model
        OutputFormat     = $Request.OutputFormat
        Task             = $Request.Task
        BestOf           = $Request.BestOf
        BeamSize         = $Request.BeamSize
        Patience         = [double]$patienceText
        Temperature      = [double]$temperatureText
        PlaySound        = $Request.PlaySound
        # Always on: see Get-FasterWhisperArgumentList. The property stays for existing CSV logs
        ShowCliProgress  = $true
        Executable       = $null
        StartTime        = Get-Date
        EndTime          = $null
        DurationSeconds  = $null
        ExitCode         = $null
        Succeeded        = $false
        ErrorMessage     = $null
    }

    $run = [pscustomobject]@{
        Summary   = $summary
        Failure   = $null
        Language  = $Request.Language
        StartInfo = $null
        Process   = $null
        TranscriptFile    = $null
        PreviousWriteTime = $null
        Outcome           = $null
    }

    $catalog = Get-FasterWhisperOptionCatalog
    $badOptions = @(
        if ($catalog.Devices -cnotcontains $Request.Device) { 'Device' }
        if ($catalog.Models -cnotcontains $Request.Model) { 'Model' }
        if ($catalog.Formats -cnotcontains $Request.OutputFormat) { 'OutputFormat' }
        if ($catalog.Tasks -cnotcontains $Request.Task) { 'Task' }
        foreach ($name in 'BestOf', 'BeamSize', 'Patience', 'Temperature') {
            if ($Request.$name -lt $catalog.$name.Minimum -or $Request.$name -gt $catalog.$name.Maximum) { $name }
        }
    )
    if ($badOptions) {
        return Close-FasterWhisperRunWithFailure -Run $run -Code 'InvalidOption' -Title 'Validation Error' -Icon 'Warning' -Message "Invalid value for: $($badOptions -join ', ')."
    }

    # The engine only warns and then writes an untranslated or poor text
    if ($Request.Model -eq 'turbo' -and $Request.Task -eq 'translate') {
        return Close-FasterWhisperRunWithFailure -Run $run -Code 'TurboCannotTranslate' -Title 'Validation Error' -Icon 'Warning' -Message "The model 'turbo' cannot translate. Choose another model."
    }

    # Language is optional
    $language = ([string]$Request.Language).Trim().ToLowerInvariant()
    if ($language -and $catalog.Languages -cnotcontains $language) {
        return Close-FasterWhisperRunWithFailure -Run $run -Code 'InvalidLanguage' -Title 'Validation Error' -Icon 'Warning' -Message "Invalid language code: '$($Request.Language)'. Please enter a language code such as 'en' (English), 'de' (German), 'fr' (French) or 'yue' (Cantonese), or leave it empty for auto-detection."
    }
    # Normalized (trimmed, lowercase) code for the executable and the summary
    $run.Language = $language
    $summary.Language = $run.Language

    $exe = if (-not [string]::IsNullOrWhiteSpace($ExecutablePath)) {
        $ExecutablePath
    }
    else {
        (Get-FasterWhisperGuiDefaultConfig).ExecutablePath
    }

    $summary.Executable = $exe

    # Anything but a bare name needs the user's OK before it is touched (looking up a UNC path
    # already connects to its host). The colon covers drive-relative paths such as C:tool.exe.
    if ($exe -match '[/\\:]') {
        # Exactly one $true: a stray "No" (7) or 'False' would also count as true
        $answer = @(& $ConfirmExecutable "The executable path is set to a custom location: '$exe'. Only proceed if you trust this executable.")
        if ($answer.Count -ne 1 -or $answer[0] -isnot [bool] -or -not $answer[0]) {
            return Close-FasterWhisperRunWithFailure -Run $run -Code 'EngineDeclined' -Title $null -Icon 'Warning' -Message 'User cancelled due to security warning.'
        }
    }

    $resolvedExe = Resolve-FasterWhisperExecutable -Executable $exe -ApplicationDirectory $ApplicationDirectory
    if (-not $resolvedExe) {
        return Close-FasterWhisperRunWithFailure -Run $run -Code 'EngineNotFound' -Title 'Transcription Engine Not Found' -Message "Transcription engine not found: $exe`n`nTo fix this:`n1. Download Faster-Whisper-XXL and extract the whole archive into the folder of this script.`n2. Or add its location to your system PATH.`n3. Or set 'ExecutablePath' in the config JSON file."
    }

    # Only .exe files run. This also catches a .cmd/.bat found via PATHEXT, and names without an
    # extension or with a trailing dot ("x.bat."), which Windows could still start as a batch file.
    $resolvedExtension = [System.IO.Path]::GetExtension($resolvedExe)
    if ($resolvedExtension -ne '.exe') {
        return Close-FasterWhisperRunWithFailure -Run $run -Code 'EngineNotAllowed' -Title 'Security Error' -Message "The configured executable path is not allowed for security reasons: Invalid executable extension '$resolvedExtension'. Only .exe files are allowed.`n`nPlease check the 'ExecutablePath' setting in your config JSON file."
    }
    $summary.Executable = $resolvedExe

    # Validate input file
    if ([string]::IsNullOrWhiteSpace($Request.InputFile) -or
        -not [System.IO.File]::Exists($Request.InputFile)) {
        return Close-FasterWhisperRunWithFailure -Run $run -Code 'InputNotFound' -Title 'Input File Required' -Icon 'Warning' -Message 'No input file selected or file not found.'
    }

    # The engine would read these as a list of recordings and replace a transcript for each of them
    if ([System.IO.Path]::GetExtension($Request.InputFile) -in '.txt', '.m3u', '.m3u8', '.lst', '.json') {
        return Close-FasterWhisperRunWithFailure -Run $run -Code 'InputNotAllowed' -Title 'Validation Error' -Icon 'Warning' -Message 'This is a list or text file, not a recording. Choose one audio or video file.'
    }

    # One absolute path for the checks, folder creation, engine arguments and the summary
    # (same base as File.Exists above: the process working directory)
    $inputFile = [System.IO.Path]::GetFullPath($Request.InputFile)
    $summary.InputFile = $inputFile

    try {
        $outputDir = if ([bool]$Request.UseInputDirectoryAsOutput -or [string]::IsNullOrWhiteSpace($Request.OutputDirectory)) {
            [System.IO.Path]::GetDirectoryName($inputFile)
        }
        else {
            [System.IO.Path]::GetFullPath($Request.OutputDirectory)
        }
        $summary.OutputDirectory = $outputDir

        if (-not [System.IO.Directory]::Exists($outputDir)) {
            [System.IO.Directory]::CreateDirectory($outputDir) | Out-Null
        }

        # Find out now, not after hours of work, that the folder is read-only
        $probe = Join-Path -Path $outputDir -ChildPath ".mitschrift-$([guid]::NewGuid()).tmp"
        [System.IO.FileStream]::new($probe, 'CreateNew', 'Write', 'None', 1, [System.IO.FileOptions]::DeleteOnClose).Dispose()
    }
    catch {
        return Close-FasterWhisperRunWithFailure -Run $run -Code 'OutputNotWritable' -Title 'Error' -Message "Could not create or access the output folder:`n$($outputDir ?? $Request.OutputDirectory)`n`nPlease check that you have write permissions to this location, or choose a different output folder.`n`nDetails: $($_.Exception.Message)"
    }

    # The engine would replace an existing file without asking
    $transcript = Get-FasterWhisperTranscriptPath -InputFile $inputFile -OutputDirectory $outputDir -OutputFormat $Request.OutputFormat
    $run.TranscriptFile = $transcript
    if ([System.IO.File]::Exists($transcript)) {
        $answer = @(& $ConfirmOverwrite $transcript)
        if ($answer.Count -ne 1 -or $answer[0] -isnot [bool] -or -not $answer[0]) {
            return Close-FasterWhisperRunWithFailure -Run $run -Code 'TranscriptExists' -Title $null -Icon 'Warning' -Message "The transcript already exists and was kept: $transcript"
        }
        $run.PreviousWriteTime = [System.IO.File]::GetLastWriteTimeUtc($transcript)
    }

    # Build arguments (passed as array via ArgumentList to handle quoting automatically)
    $argList = Get-FasterWhisperArgumentList `
        -InputFile $inputFile `
        -Device $Request.Device `
        -Language $run.Language `
        -Model $Request.Model `
        -OutputDirectory $outputDir `
        -OutputFormat $Request.OutputFormat `
        -Task $Request.Task `
        -BestOf $Request.BestOf `
        -BeamSize $Request.BeamSize `
        -Patience $patienceText `
        -Temperature $temperatureText `
        -PlayConfirmationSound ([bool]$Request.PlaySound)

    $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $startInfo.FileName = $resolvedExe
    foreach ($arg in $argList) { [void]$startInfo.ArgumentList.Add([string]$arg) }
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $false
    $startInfo.WorkingDirectory = [System.IO.Path]::GetDirectoryName($resolvedExe)

    $run.StartInfo = $startInfo
    return $run
}
