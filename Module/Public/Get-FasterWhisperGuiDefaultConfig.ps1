<#
.SYNOPSIS
    Returns the built-in default of every configuration key.

.OUTPUTS
    System.Management.Automation.PSCustomObject with the 13 configuration keys.

.EXAMPLE
    (Get-FasterWhisperGuiDefaultConfig).Model
#>
function Get-FasterWhisperGuiDefaultConfig {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    [pscustomobject]@{
        ExecutablePath = 'faster-whisper-xxl.exe'
        Device = 'cpu'
        Language = ''
        Model = 'medium'
        OutputFormat = 'txt'
        Task = 'transcribe'
        BestOf = 3
        BeamSize = 5
        Patience = 1.0
        Temperature = 0.0
        PlayConfirmationSound = $false
        ShowCliProgress = $false
        UseInputDirectoryAsOutput = $true
    }
}
