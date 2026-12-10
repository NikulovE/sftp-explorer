[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$ExportCsv,

    [ValidateSet('2.0.75.0', '2.0.73.0')]
    [string]$PackageVersion = '2.0.75.0',

    [string]$OutputFolder = (Join-Path $PSScriptRoot 'Import')
)

$ErrorActionPreference = 'Stop'
$original = (Resolve-Path -LiteralPath $ExportCsv).Path
$rows = @(Import-Csv -LiteralPath $original -Encoding UTF8)
if ($rows.Count -eq 0) { throw 'The Partner Center CSV contains no listing fields.' }

$headers = @($rows[0].PSObject.Properties.Name)
if ('Field' -notin $headers -or 'ID' -notin $headers -or 'default' -notin $headers -or
    ('Type' -notin $headers -and 'Type (Type)' -notin $headers)) {
    throw 'Select the original Microsoft Partner Center MSIX Store listings export.'
}

$outputPath = [IO.Path]::GetFullPath($OutputFolder).TrimEnd('\', '/')
$rootName = [IO.Path]::GetFileName($outputPath)
$outCsv = Join-Path $outputPath 'StoreListings.csv'
if ($original -eq $outCsv) { throw 'Choose a different output folder to preserve the original export.' }
$otherCsvs = @(Get-ChildItem -LiteralPath $outputPath -Filter '*.csv' -File -ErrorAction SilentlyContinue |
    Where-Object FullName -NE $outCsv)
if ($otherCsvs.Count -gt 0) {
    throw 'The import folder must have only one CSV. Choose an output folder with no other CSV files.'
}

$locales = [ordered]@{
    'en-US' = @('en-us')
    'es-ES' = @('es-es')
    'es-MX' = @('es-mx')
    'id-ID' = @('id-id')
    'pt-BR' = @('pt-br')
    'pt-PT' = @('pt-pt')
    'ru-RU' = @('ru-ru')
    'ru' = @('ru')
    'zh-CN' = @('zh-cn', 'zh-hans-cn', 'zh-hans')
    'zh-TW' = @('zh-tw', 'zh-hant-tw', 'zh-hant')
}
$screenshots = @(
    '01-remote-file-manager.png'
    '02-ssh-terminal.png'
    '03-saved-connections.png'
    '04-new-connection.png'
    '05-file-actions.png'
)

function Get-ListingSections([string]$Path) {
    $sections = @{}
    $heading = ''
    foreach ($line in (Get-Content -LiteralPath $Path -Encoding UTF8)) {
        if ($line -match '^\[(.+)\]$') {
            $heading = $Matches[1]
            $sections[$heading] = [Collections.Generic.List[string]]::new()
        } elseif ($heading) {
            $sections[$heading].Add($line)
        }
    }
    foreach ($key in @($sections.Keys)) {
        $sections[$key] = ($sections[$key] -join [Environment]::NewLine).Trim()
    }
    return $sections
}

function Normalize-Field([string]$Name) {
    return ($Name -replace '[^a-zA-Z0-9]', '').ToLowerInvariant()
}

$rowMap = @{}
foreach ($row in $rows) {
    $key = Normalize-Field $row.Field
    if ($rowMap.ContainsKey($key)) { throw "Duplicate field in the export: $($row.Field)." }
    $rowMap[$key] = $row
}

$assets = [Collections.Generic.HashSet[string]]::new()
$missing = [Collections.Generic.HashSet[string]]::new()

function Set-Field([string[]]$Names, [string]$Column, [string]$Value, [switch]$File, [switch]$Required) {
    $row = $null
    foreach ($name in $Names) {
        $key = Normalize-Field $name
        if ($rowMap.ContainsKey($key)) {
            $row = $rowMap[$key]
            break
        }
    }
    if (-not $row) {
        if ($Required) { throw "Required MSIX listing field absent from export: $($Names[0])." }
        $null = $missing.Add($Names[0])
        return
    }

    if ($File) {
        $asset = Join-Path $PSScriptRoot $Value
        if (-not (Test-Path -LiteralPath $asset -PathType Leaf)) { throw "Local listing image missing: $asset" }
        $null = $assets.Add($Value)
        $Value = "$rootName/$Value"
    }
    $row.PSObject.Properties[$Column].Value = $Value
}

$releaseHeading = if ($PackageVersion -eq '2.0.73.0') { "What's new for 2.0.73.0" } else { "What's new in this version" }
foreach ($locale in $locales.Keys) {
    $columns = @($headers | Where-Object { $_ -in $locales[$locale] })
    if ($columns.Count -eq 0) {
        $column = $locales[$locale][0]
        $headers += $column
        foreach ($row in $rows) {
            $row | Add-Member -NotePropertyName $column -NotePropertyValue ''
        }
        $columns = @($column)
    }

    $fields = Get-ListingSections (Join-Path $PSScriptRoot "$locale/Listing.txt")
    $features = $fields['Product features'] -split '\r?\n'
    $keywords = $fields['Keywords'] -split '\r?\n'
    $captions = $fields['Screenshot captions'] -split '\r?\n'

    foreach ($column in $columns) {
        Set-Field @('Title', 'ProductName') $column $fields['Product name'] -Required
        Set-Field @('Description') $column $fields['Description'] -Required
        Set-Field @('ReleaseNotes', 'WhatsNew') $column $fields[$releaseHeading]
        Set-Field @('ShortTitle') $column $fields['Short title']
        Set-Field @('ShortDescription') $column $fields['Short description']
        Set-Field @('Copyright', 'CopyrightAndTrademarkInfo') $column $fields['Copyright and trademark info']
        Set-Field @('DevelopedBy', 'DeveloperName', 'Developer', 'Author') $column $fields['Developed by']

        for ($i = 1; $i -le $features.Count; $i++) {
            Set-Field @("Feature$i", "ProductFeatures$i", "ProductFeature$i") $column $features[$i - 1]
        }
        for ($i = 1; $i -le $keywords.Count; $i++) {
            Set-Field @("SearchTerm$i", "SearchTerms$i", "Keyword$i", "Keywords$i") $column $keywords[$i - 1]
        }
        for ($i = 1; $i -le $screenshots.Count; $i++) {
            Set-Field @("DesktopScreenshot$i") $column "$locale/Screenshots/$($screenshots[$i - 1])" -File -Required
            Set-Field @("DesktopScreenshot$($i)Caption", "DesktopScreenshotCaption$i", "DesktopScreenshot$($i)Description") $column $captions[$i - 1]
        }

        Set-Field @('StoreLogo300x300', 'AppTileIcon') $column 'Artwork/App-tile-300x300.png' -File
        Set-Field @('StoreLogo150x150') $column 'Artwork/App-tile-150x150.png' -File
        Set-Field @('StoreLogo71x71') $column 'Artwork/App-tile-71x71.png' -File
        Set-Field @('StoreLogo1080x1080', 'StoreLogoSquare', 'BoxArt') $column 'Artwork/Box-1080x1080.png' -File
        Set-Field @('StoreLogo720x1080', 'StoreLogoPortrait', 'PosterArt') $column 'Artwork/Poster-720x1080.png' -File
        Set-Field @('SuperHeroArt', 'SuperHeroArt1920x1080') $column 'Artwork/Super-hero-1920x1080.png' -File
    }
}

New-Item -ItemType Directory -Force -Path $outputPath | Out-Null
foreach ($relative in $assets) {
    $destination = Join-Path $outputPath $relative
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destination) | Out-Null
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $relative) -Destination $destination -Force
}
$rows | Select-Object -Property $headers | Export-Csv -LiteralPath $outCsv -NoTypeInformation -Encoding UTF8

if ($missing.Count) {
    $names = ($missing | Sort-Object) -join ', '
    Write-Warning "Fields unavailable in the export: $names. Use Listing.txt and Artwork to fill the corresponding fields in Partner Center."
}
Write-Output $outCsv
