@{
    RootModule = 'FasterWhisperStandaloneGui.psm1'
    ModuleVersion = '1.0.0'
    GUID = 'b3d8b7a7-32d5-4e0e-a4f7-52eaa248a12f'
    Author = 'sebastianspicker'
    CompanyName = ''
    Copyright = ''
    PowerShellVersion = '7.4'
    CompatiblePSEditions = @('Core')
    Description = 'Runs Faster-Whisper-XXL for the Mitschrift window: configuration, checks, process and run summary.'

    FunctionsToExport = @(
        'Get-FasterWhisperOptionCatalog',
        'Get-FasterWhisperGuiConfig',
        'Get-FasterWhisperGuiDefaultConfig',
        'Get-FasterWhisperTranscriptPath',
        'Get-FasterWhisperEngineStatus',
        'Initialize-FasterWhisperRun',
        'Invoke-FasterWhisperRun',
        'Complete-FasterWhisperRun'
    )

    CmdletsToExport = @()
    VariablesToExport = @()
    AliasesToExport = @()
}
