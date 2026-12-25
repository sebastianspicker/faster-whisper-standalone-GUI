function Get-FasterWhisperArgumentList {
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [string]$InputFile,

        [Parameter(Mandatory)]
        [string]$Device,

        [Parameter(Mandatory)]
        [string]$Model,

        [Parameter(Mandatory)]
        [string]$OutputDirectory,

        [Parameter(Mandatory)]
        [string]$OutputFormat,

        [Parameter(Mandatory)]
        [string]$Task,

        [Parameter(Mandatory)]
        [int]$BestOf,

        [Parameter(Mandatory)]
        [int]$BeamSize,

        [Parameter(Mandatory)]
        [string]$Patience,

        [Parameter(Mandatory)]
        [string]$Temperature,

        [Parameter()]
        [AllowEmptyString()]
        [string]$Language = '',

        [Parameter(Mandatory)]
        [bool]$PlayConfirmationSound
    )

    $argList = @(
        $InputFile
        '--device', $Device
    )

    if (-not [string]::IsNullOrWhiteSpace($Language)) {
        $argList += @('--language', $Language)
    }

    $argList += @(
        '--model', $Model
        '--output_dir', $OutputDirectory
        # The engine's own 'txt' has a time range on every line. Its 'text' is plain and also ends in .txt
        '--output_format', ($OutputFormat -eq 'txt' ? 'text' : $OutputFormat)
        '--task', $Task
        '--best_of', $BestOf
        '--beam_size', $BeamSize
        '--patience', $Patience
        '--temperature', $Temperature
        # Without this the engine prints the transcript itself, in plain view, to the console
        '--print_progress'
    )

    if (-not $PlayConfirmationSound) { $argList += '--beep_off' }

    return [string[]]$argList
}
