<#
.SYNOPSIS
    Resolves the configured executable to a full path, or returns $null when not found.

.DESCRIPTION
    A bare name is looked up in ApplicationDirectory, then in its subfolder Faster-Whisper-XXL (the
    folder inside the engine's release archive), then on PATH (applications only). A name without
    an extension is also tried as <name>.exe, matching how PATH lookup applies PATHEXT.
    A value containing a path separator must be an existing file (relative values are resolved
    against ApplicationDirectory, like bare names) and is returned as a full path.
#>
function Resolve-FasterWhisperExecutable {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Executable,

        [Parameter()]
        [AllowEmptyString()]
        [string]$ApplicationDirectory = ''
    )

    # Get-Command would expand these and return whatever matches first
    if ([System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters($Executable) -and
        $Executable -notmatch '[/\\:]') { return $null }

    # The colon covers drive-relative paths such as C:tool.exe
    if ($Executable -match '[/\\:]') {
        # Relative paths are relative to the application folder, like bare names
        if (-not [System.IO.Path]::IsPathRooted($Executable) -and -not [string]::IsNullOrWhiteSpace($ApplicationDirectory)) {
            $Executable = Join-Path -Path $ApplicationDirectory -ChildPath $Executable
        }
        if (Test-Path -LiteralPath $Executable -PathType Leaf) {
            return (Convert-Path -LiteralPath $Executable)
        }
        return $null
    }

    if (-not [string]::IsNullOrWhiteSpace($ApplicationDirectory)) {
        $names = @($Executable)
        if (-not [System.IO.Path]::GetExtension($Executable)) { $names += "$Executable.exe" }
        foreach ($folder in $ApplicationDirectory, (Join-Path -Path $ApplicationDirectory -ChildPath 'Faster-Whisper-XXL')) {
            foreach ($name in $names) {
                $candidate = Join-Path -Path $folder -ChildPath $name
                if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                    return (Convert-Path -LiteralPath $candidate)
                }
            }
        }
    }

    $command = Get-Command -Name $Executable -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($command) { return [string]$command.Source }

    return $null
}
