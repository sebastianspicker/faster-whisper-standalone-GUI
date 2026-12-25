# Interface text and formatting. No WPF here, so all of it can be tested on any system.

# One entry of a drop-down. A class, because WPF binds to real properties only.
class Choice {
    [string]$Value
    [string]$Text
    [string]$Help = ''
    # Screen readers and type-to-select use this
    [string] ToString() { return $this.Text }
}

<#
.SYNOPSIS
    Loads the interface text for a culture: German for de-*, otherwise English.
#>
function Import-InterfaceText {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][cultureinfo]$Culture)

    $language = $Culture.TwoLetterISOLanguageName -eq 'de' ? 'de' : 'en'
    return Import-PowerShellDataFile -LiteralPath (Join-Path $Path "Strings.$language.psd1")
}

<#
.SYNOPSIS
    Returns one text with its placeholders filled in.
#>
function Get-Text {
    param([Parameter(Mandatory)][string]$Key, [Parameter(ValueFromRemainingArguments)][object[]]$Values)

    $text = $script:App.Strings.Text[$Key]
    if ($null -eq $text) { throw "Missing interface text: $Key" }
    if ($Values) { return $text -f $Values }
    return $text
}

<#
.SYNOPSIS
    Returns the text of a button or label with "_" before its access key.
#>
function Get-AccessText {
    param([Parameter(Mandatory)][string]$Key)

    $text = Get-Text $Key
    $letter = $script:App.Strings.AccessKeys[$Key]
    if (-not $letter) { return $text }
    return $text.Insert($text.IndexOf($letter, [StringComparison]::OrdinalIgnoreCase), '_')
}

<#
.SYNOPSIS
    Returns the languages for the drop-down: automatic, then frequent ones, then all others by name.
#>
function Get-LanguageChoice {
    param([Parameter(Mandatory)][string[]]$Codes)

    $names = $script:App.Strings.Languages
    $frequent = 'de', 'en', 'fr', 'it', 'es'
    $others = $Codes.Where({ $_ -notin $frequent }) | Sort-Object { $names[$_] } -Culture $script:App.Culture.Name
    [Choice]@{ Value = ''; Text = Get-Text 'lang.auto' }
    foreach ($code in @($frequent) + @($others)) { [Choice]@{ Value = $code; Text = $names[$code] } }
}

<#
.SYNOPSIS
    Builds drop-down entries from values and their text keys (<Prefix>.<value>, optional .help).
#>
function Get-Choice {
    param([Parameter(Mandatory)][string]$Prefix, [Parameter(Mandatory)][string[]]$Values)

    foreach ($value in $Values) {
        $help = $script:App.Strings.Text["$Prefix.$value.help"]
        [Choice]@{ Value = $value; Text = Get-Text "$Prefix.$value"; Help = [string]$help }
    }
}

function Format-Elapsed {
    param([Parameter(Mandatory)][timespan]$Time)
    return '{0}:{1:00}:{2:00}' -f [Math]::Floor($Time.TotalHours), $Time.Minutes, $Time.Seconds
}

function Format-FileSize {
    param([Parameter(Mandatory)][long]$Bytes)

    $value, $unit = if ($Bytes -ge 1GB) { ($Bytes / 1GB), 'GB' } elseif ($Bytes -ge 1MB) { ($Bytes / 1MB), 'MB' } else { ($Bytes / 1KB), 'KB' }
    $digits = $unit -eq 'GB' ? 'N1' : 'N0'
    return '{0} {1}' -f $value.ToString($digits, $script:App.Culture), $unit
}

# Exit codes of a crash are only recognizable, and searchable, in hexadecimal
function Format-ExitCode {
    param([Parameter(Mandatory)][int]$Code)
    if ($Code -ge 0 -and $Code -le 255) { return [string]$Code }
    return '0x{0:X8}' -f $Code
}

function Test-MediaFile {
    param([Parameter(Mandatory)][string]$Path)
    return [System.IO.Path]::GetExtension($Path) -in $script:MediaExtensions
}

$script:MediaExtensions = '.mp3', '.wav', '.m4a', '.mp4', '.aac', '.aif', '.aiff', '.avi', '.flac', '.m4b', '.m4v', '.mka',
    '.mkv', '.mov', '.mpeg', '.mpg', '.oga', '.ogg', '.opus', '.webm', '.wma', '.wmv'
