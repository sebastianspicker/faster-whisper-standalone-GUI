<#
.SYNOPSIS
    Reads one configuration value, falling back to the default and recording why.

.DESCRIPTION
    A missing, null or blank value yields the default without an issue. A value of the wrong type,
    or one that is not in Allowed, yields the default and adds an issue
    of the kind 'Value'. Numbers outside Range are limited to it and add an issue as well.
    Strings are trimmed; choices are also lower-cased.
#>
function Read-ConfigValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object]$Object,

        [Parameter(Mandatory)]
        [string]$Key,

        [Parameter(Mandatory)]
        [ValidateSet('string', 'int', 'double', 'bool')]
        [string]$Type,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [object]$Default,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]$IssueList,

        [Parameter()]
        [string[]]$Allowed,

        [Parameter()]
        [hashtable]$Range
    )

    $property = $Object.PSObject.Properties[$Key]
    if (-not $property -or $null -eq $property.Value) { return $Default }

    $value = $property.Value
    if ($value -is [string]) {
        $value = $value.Trim()
        if ($value -eq '') { return $Default }
    }

    $issue = [pscustomobject]@{ Kind = 'Value'; Key = $Key; Detail = [string]$property.Value }

    switch ($Type) {
        'string' {
            # A control character means unescaped backslashes: "C:\tools" contains a tab
            if ($value -isnot [string] -or $value -match '\p{Cc}') { break }
            if ($Allowed) { $value = $value.ToLowerInvariant() }
            if ($Allowed -and $Allowed -cnotcontains $value) { break }
            return $value
        }
        'bool' {
            if ($value -is [bool]) { return $value }
            if ($value -is [string] -and $value -in 'true', 'false') { return $value -eq 'true' }
        }
        default {
            $number = 0.0
            if ($value -is [string]) {
                # Float allows no thousands separator, so "0,2" is rejected instead of read as 2
                $float = [System.Globalization.NumberStyles]::Float
                if (-not [double]::TryParse($value, $float, [cultureinfo]::InvariantCulture, [ref]$number)) { break }
            }
            elseif ($value -is [ValueType] -and $value -isnot [bool] -and $value -isnot [datetime]) {
                $number = [double]$value
            }
            else { break }
            if ([double]::IsNaN($number)) { break }

            $limited = [Math]::Clamp($number, [double]$Range.Minimum, [double]$Range.Maximum)
            if ($limited -ne $number) { $IssueList.Add($issue) }
            if ($Type -eq 'int') { return [int][Math]::Round($limited, [MidpointRounding]::AwayFromZero) }
            # One decimal place is what the window shows and the engine gets
            return [Math]::Round($limited, 1, [MidpointRounding]::AwayFromZero)
        }
    }

    $IssueList.Add($issue)
    return $Default
}
