$ErrorActionPreference = 'Stop'

$publicFunctions = @(Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'Public') -Filter '*.ps1' -File)
$privateFunctions = @(Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'Private') -Filter '*.ps1' -File)

# The manifest (FunctionsToExport) is the single export list.
foreach ($file in @($privateFunctions + $publicFunctions)) {
    . $file.FullName
}
