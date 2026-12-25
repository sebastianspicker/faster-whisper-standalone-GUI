<#
.SYNOPSIS
    Returns the allowed values and numeric ranges for the Faster Whisper options.

.DESCRIPTION
    Single source of truth for the option values offered by the GUI (dropdowns, slider limits)
    and enforced by the config loader and by Initialize-FasterWhisperRun.

.OUTPUTS
    System.Collections.Hashtable
    A hashtable with the following keys:
    - Devices: Array of allowed device values ('cpu', 'cuda')
    - Models: Array of allowed model values ('base', 'medium', 'turbo', 'large-v2', 'large-v3')
    - Formats: Array of allowed output format values ('txt', 'srt', 'vtt')
    - Tasks: Array of allowed task values ('transcribe', 'translate')
    - Languages: Array of the language codes Whisper knows
    - ModelSizes: Hashtable with the download size of each model in MB
    - BestOf, BeamSize: Hashtable with Minimum and Maximum (1 to 10)
    - Patience: Hashtable with Minimum and Maximum (0.1 to 2.0)
    - Temperature: Hashtable with Minimum and Maximum (0.0 to 1.0)

.EXAMPLE
    $catalog = Get-FasterWhisperOptionCatalog
    $catalog.Devices         # Returns @('cpu', 'cuda')
    $catalog.BestOf.Maximum  # Returns 10
#>
function Get-FasterWhisperOptionCatalog {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param()

    return @{
        Devices     = @('cpu', 'cuda')
        Models      = @('base', 'medium', 'turbo', 'large-v2', 'large-v3')
        Formats     = @('txt', 'srt', 'vtt')
        Tasks       = @('transcribe', 'translate')
        # The codes Whisper knows; the engine rejects all others ('jw' is Javanese)
        Languages   = @(
            'af', 'am', 'ar', 'as', 'az', 'ba', 'be', 'bg', 'bn', 'bo', 'br', 'bs', 'ca', 'cs', 'cy',
            'da', 'de', 'el', 'en', 'es', 'et', 'eu', 'fa', 'fi', 'fo', 'fr', 'gl', 'gu', 'ha', 'haw',
            'he', 'hi', 'hr', 'ht', 'hu', 'hy', 'id', 'is', 'it', 'ja', 'jw', 'ka', 'kk', 'km', 'kn',
            'ko', 'la', 'lb', 'ln', 'lo', 'lt', 'lv', 'mg', 'mi', 'mk', 'ml', 'mn', 'mr', 'ms', 'mt',
            'my', 'ne', 'nl', 'nn', 'no', 'oc', 'pa', 'pl', 'ps', 'pt', 'ro', 'ru', 'sa', 'sd', 'si',
            'sk', 'sl', 'sn', 'so', 'sq', 'sr', 'su', 'sv', 'sw', 'ta', 'te', 'tg', 'th', 'tk', 'tl',
            'tr', 'tt', 'uk', 'ur', 'uz', 'vi', 'yi', 'yo', 'yue', 'zh'
        )
        # Size of the one-time download per model, in MB
        ModelSizes  = @{ 'base' = 150; 'medium' = 1530; 'turbo' = 1620; 'large-v2' = 3090; 'large-v3' = 3090 }
        BestOf      = @{ Minimum = 1; Maximum = 10 }
        BeamSize    = @{ Minimum = 1; Maximum = 10 }
        # 0 would make beam search wait for zero finished candidates
        Patience    = @{ Minimum = 0.1; Maximum = 2.0 }
        # Above 1.0 the engine has no temperature left to try and crashes
        Temperature = @{ Minimum = 0.0; Maximum = 1.0 }
    }
}
