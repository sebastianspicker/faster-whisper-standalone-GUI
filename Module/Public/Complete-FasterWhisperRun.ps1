<#
.SYNOPSIS
    Finalizes the summary of a run whose process has exited.

.DESCRIPTION
    Sets EndTime, DurationSeconds, ExitCode and Succeeded on the summary and, for a failed run
    without an error message, a default ErrorMessage. The engine's exit code alone is not reliable:
    it can crash while closing after a complete transcript, and it can return 0 without writing
    one. Run.Outcome therefore depends on whether a new, non-empty transcript exists:
    - Completed: new transcript, exit code 0
    - CompletedWithWarning: new transcript, another exit code
    - NoTranscript: no new transcript, exit code 0
    - Failed: no new transcript, another exit code
    - Stopped: stopped by the user before the engine finished
    Succeeded is $true for the first two. Disposes Run.Process and sets it to $null.
    Idempotent: when the summary already has an EndTime it is returned unchanged.

.PARAMETER Run
    The run object returned by Initialize-FasterWhisperRun.

.PARAMETER ExitCode
    Exit code of the engine process.

.PARAMETER StoppedByUser
    Marks a non-zero exit as stopped by the user ('Transcription stopped by user.').

.OUTPUTS
    System.Management.Automation.PSCustomObject (the run summary).

.EXAMPLE
    $summary = Complete-FasterWhisperRun -Run $run -ExitCode $run.Process.ExitCode
#>
function Complete-FasterWhisperRun {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Run,

        [Parameter(Mandatory)]
        [int]$ExitCode,

        [Parameter()]
        [switch]$StoppedByUser
    )

    $summary = $Run.Summary
    if ($null -ne $summary.EndTime) { return $summary }

    $file = [System.IO.FileInfo]::new($Run.TranscriptFile)
    $isNew = $file.Exists -and $file.Length -gt 0 -and
        ($null -eq $Run.PreviousWriteTime -or $file.LastWriteTimeUtc -ne $Run.PreviousWriteTime)

    $Run.Outcome = if ($StoppedByUser -and $ExitCode -ne 0) { 'Stopped' }
    elseif ($isNew) { $ExitCode -eq 0 ? 'Completed' : 'CompletedWithWarning' }
    else { $ExitCode -eq 0 ? 'NoTranscript' : 'Failed' }

    $errorMessage = switch ($Run.Outcome) {
        'Completed' { '' }
        'CompletedWithWarning' { "The transcript was written, but the engine then reported a problem (exit code $ExitCode)." }
        'NoTranscript' { 'The engine finished without an error, but wrote no transcript.' }
        'Stopped' { 'Transcription stopped by user.' }
        'Failed' { "Transcription failed (exit code $ExitCode).`nCheck the console window for details, or try a different model size or device setting." }
    }
    $succeeded = $Run.Outcome -in 'Completed', 'CompletedWithWarning'
    $null = Close-FasterWhisperRunSummary -Summary $summary -ExitCode $ExitCode -Succeeded:$succeeded -ErrorMessage $errorMessage

    if ($Run.Process -is [System.IDisposable]) { $Run.Process.Dispose() }
    $Run.Process = $null

    return $summary
}
