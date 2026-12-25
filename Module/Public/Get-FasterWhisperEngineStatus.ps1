<#
.SYNOPSIS
    Tells whether the transcription engine and a model are in place, without starting anything.

.DESCRIPTION
    A custom ExecutablePath (anything but a bare name) is not looked up, because touching it needs
    the user's consent first; the state is then Unconfirmed unless Confirmed is set.

.OUTPUTS
    System.Management.Automation.PSCustomObject with the properties State ('Found', 'Missing' or
    'Unconfirmed'), Path (full path or $null) and ModelReady ($true, $false, or $null when the
    engine was not looked up or not found).

.EXAMPLE
    Get-FasterWhisperEngineStatus -ExecutablePath $config.ExecutablePath -ApplicationDirectory $PSScriptRoot -Model medium
#>
function Get-FasterWhisperEngineStatus {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$ExecutablePath,

        [Parameter(Mandatory)]
        [string]$ApplicationDirectory,

        [Parameter(Mandatory)]
        [string]$Model,

        [Parameter()]
        [switch]$Confirmed
    )

    $status = [pscustomobject]@{ State = 'Unconfirmed'; Path = $null; ModelReady = $null }
    if ($ExecutablePath -match '[/\\:]' -and -not $Confirmed) { return $status }

    $status.Path = Resolve-FasterWhisperExecutable -Executable $ExecutablePath -ApplicationDirectory $ApplicationDirectory
    if (-not $status.Path) {
        $status.Path = $null
        $status.State = 'Missing'
        return $status
    }
    $status.State = 'Found'

    # Where the engine stores a model, and the files it checks before it downloads one
    $name = $Model -eq 'turbo' ? 'large-v3-turbo' : $Model
    $folder = [System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($status.Path), '_models', "faster-whisper-$name")
    $missing = @('config.json', 'model.bin', 'tokenizer.json').Where({ -not [System.IO.File]::Exists([System.IO.Path]::Combine($folder, $_)) })
    $status.ModelReady = $missing.Count -eq 0
    return $status
}
