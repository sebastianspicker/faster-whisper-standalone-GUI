<#
.SYNOPSIS
    Finalizes a run summary record in place (keeps the property order unchanged).

.DESCRIPTION
    Sets EndTime, DurationSeconds (rounded to 0.1), ExitCode and Succeeded. ErrorMessage is only
    set when the summary has no message yet.
#>
function Close-FasterWhisperRunSummary {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Summary,

        [Parameter()]
        [AllowNull()]
        [object]$ExitCode = $null,

        [Parameter()]
        [switch]$Succeeded,

        [Parameter()]
        [AllowEmptyString()]
        [string]$ErrorMessage = ''
    )

    $Summary.EndTime = Get-Date
    $Summary.DurationSeconds = [Math]::Round(($Summary.EndTime.ToUniversalTime() - $Summary.StartTime.ToUniversalTime()).TotalSeconds, 1)
    $Summary.ExitCode = $ExitCode
    $Summary.Succeeded = [bool]$Succeeded

    if ($ErrorMessage -and [string]::IsNullOrEmpty($Summary.ErrorMessage)) {
        $Summary.ErrorMessage = $ErrorMessage
    }

    return $Summary
}
