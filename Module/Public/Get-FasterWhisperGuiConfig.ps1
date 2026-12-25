<#
.SYNOPSIS
    Loads the GUI configuration from a JSON file, falling back to defaults.

.DESCRIPTION
    A missing or empty file yields the default configuration. An unreadable file does too, and so
    does each invalid value; pass IssueList to learn about both. Text values are trimmed, choices
    and the language code are lower-cased, numbers are limited to the ranges of the option catalog
    and rounded to one decimal place.

.PARAMETER ConfigPath
    Path of the JSON config file. The file does not have to exist.

.PARAMETER IssueList
    Optional list that receives one object per problem, with the properties Kind ('File', 'Value'
    or 'UnknownKey'), Key and Detail.

.OUTPUTS
    System.Management.Automation.PSCustomObject with the 13 configuration keys.

.EXAMPLE
    $issues = [System.Collections.Generic.List[object]]::new()
    $config = Get-FasterWhisperGuiConfig -ConfigPath .\run_faster_whisper_xxl.config.json -IssueList $issues
#>
function Get-FasterWhisperGuiConfig {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$ConfigPath,

        [Parameter()]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[object]]$IssueList = [System.Collections.Generic.List[object]]::new()
    )

    $defaults = Get-FasterWhisperGuiDefaultConfig
    $catalog = Get-FasterWhisperOptionCatalog

    $parsed = $null
    try {
        if (Test-Path -LiteralPath $ConfigPath) { $parsed = Get-JsonObjectFromFile -Path $ConfigPath }
    }
    catch {
        $IssueList.Add([pscustomobject]@{ Kind = 'File'; Key = $null; Detail = $_.Exception.Message })
    }
    # An empty object makes every key fall back to its default below
    if (-not $parsed) { $parsed = [pscustomobject]@{} }

    foreach ($name in $parsed.PSObject.Properties.Name) {
        if ($name -notin $defaults.PSObject.Properties.Name) {
            $IssueList.Add([pscustomobject]@{ Kind = 'UnknownKey'; Key = $name; Detail = $null })
        }
    }

    $rules = [ordered]@{
        ExecutablePath            = @{ Type = 'string' }
        Device                    = @{ Type = 'string'; Allowed = $catalog.Devices }
        Language                  = @{ Type = 'string'; Allowed = $catalog.Languages }
        Model                     = @{ Type = 'string'; Allowed = $catalog.Models }
        OutputFormat              = @{ Type = 'string'; Allowed = $catalog.Formats }
        Task                      = @{ Type = 'string'; Allowed = $catalog.Tasks }
        BestOf                    = @{ Type = 'int'; Range = $catalog.BestOf }
        BeamSize                  = @{ Type = 'int'; Range = $catalog.BeamSize }
        Patience                  = @{ Type = 'double'; Range = $catalog.Patience }
        Temperature               = @{ Type = 'double'; Range = $catalog.Temperature }
        PlayConfirmationSound     = @{ Type = 'bool' }
        ShowCliProgress           = @{ Type = 'bool' }
        UseInputDirectoryAsOutput = @{ Type = 'bool' }
    }

    $config = [ordered]@{}
    foreach ($key in $rules.Keys) {
        $rule = $rules[$key]
        $config[$key] = Read-ConfigValue -Object $parsed -Key $key -Default $defaults.$key -IssueList $IssueList @rule
    }
    return [pscustomobject]$config
}
