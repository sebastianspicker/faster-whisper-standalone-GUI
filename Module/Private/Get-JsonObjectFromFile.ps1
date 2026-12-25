<#
.SYNOPSIS
    Reads one JSON object from a file. Returns $null for an empty file and throws for anything
    that is not a readable JSON object.
#>
function Get-JsonObjectFromFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $raw = Get-Content -LiteralPath $Path -Raw -Encoding utf8 -ErrorAction Stop
    if ([string]::IsNullOrWhiteSpace($raw)) { return $null }

    # -NoEnumerate: otherwise [{...}] would be unwrapped and accepted
    $parsed = ConvertFrom-Json -InputObject $raw -NoEnumerate -ErrorAction Stop
    if ($parsed -isnot [System.Management.Automation.PSCustomObject]) {
        throw 'The file must contain one JSON object: { ... }'
    }
    return $parsed
}
