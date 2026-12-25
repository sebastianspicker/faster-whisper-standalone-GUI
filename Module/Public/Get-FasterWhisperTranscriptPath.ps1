<#
.SYNOPSIS
    Returns the path of the file the engine writes for a recording.

.DESCRIPTION
    The engine takes the name of the recording without its last extension and adds the format.

.OUTPUTS
    System.String

.EXAMPLE
    Get-FasterWhisperTranscriptPath -InputFile C:\a\talk.v2.mp3 -OutputDirectory C:\a -OutputFormat txt
    # C:\a\talk.v2.txt
#>
function Get-FasterWhisperTranscriptPath {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$InputFile,

        [Parameter(Mandatory)]
        [string]$OutputDirectory,

        [Parameter(Mandatory)]
        [string]$OutputFormat
    )

    $name = [System.IO.Path]::GetFileNameWithoutExtension($InputFile)
    return [System.IO.Path]::Combine($OutputDirectory, "$name.$OutputFormat")
}
