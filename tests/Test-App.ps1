<#
    Runs the real app window and the command-line version on the sample PDF, checks the results,
    and saves screenshots. Used by .github/workflows/preview.yml; also works on any Windows PC:

        powershell -NoProfile -ExecutionPolicy Bypass -STA -File tests\Test-App.ps1 -OutDir <folder>

    The window is drawn off-screen, no message boxes appear, and only -OutDir and a temporary
    folder are written to. The exit code is the number of failed checks.
#>
param([Parameter(Mandatory = $true)][string]$OutDir)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path
$work = Join-Path ([System.IO.Path]::GetTempPath()) ('rodriextract_test_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
$realLocalAppData = $env:LOCALAPPDATA
$env:LOCALAPPDATA = $work          # keeps the test out of the app's own log

$results = New-Object System.Collections.ArrayList
function Test-That {
    param([string]$Name, [bool]$Ok)
    [void]$results.Add([pscustomobject]@{ name = $Name; ok = $Ok })
    if ($Ok) { Write-Host "PASS  $Name" } else { Write-Host "FAIL  $Name" }
}
function Save-Window {
    param([string]$Name)
    [System.Windows.Forms.Application]::DoEvents()
    $bmp = New-Object System.Drawing.Bitmap($form.Width, $form.Height)
    $form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $form.Width, $form.Height)))
    $bmp.Save((Join-Path $OutDir "$Name.png"), [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
}

try {
    $docs = Join-Path $work 'Documents'
    New-Item -ItemType Directory -Path $docs | Out-Null
    $pdf = Join-Path $docs 'sample.pdf'
    Copy-Item -LiteralPath (Join-Path $repo 'diagnostic\diagnose-sample.pdf') -Destination $pdf
    $bad = Join-Path $docs 'damaged.pdf'
    Set-Content -LiteralPath $bad -Value 'not a pdf' -Encoding ASCII

    # ---- the window -------------------------------------------------------------------------
    . (Join-Path $repo 'rodriextract.ps1') -LoadOnly
    $script:Silent = $true
    $form.StartPosition = 'Manual'
    $form.ShowInTaskbar = $false
    $form.Location = New-Object System.Drawing.Point(-4000, -4000)
    $form.Show()
    Test-That 'The window opens with the Extract button off' (-not $btnStart.Enabled)
    Save-Window '1-start'

    Set-Selection @($bad.Replace('.pdf', '.txt'))
    Test-That 'A file that is not a PDF is refused' (-not $btnStart.Enabled)

    Set-Selection @($pdf)
    Test-That 'Choosing a PDF turns the Extract button on' ($btnStart.Enabled)
    $lblTarget.Text = 'C:\Documents\sample.pdf'      # a tidy path for the picture
    Save-Window '2-chosen'

    Start-Extraction
    $saved = @(Get-ChildItem -LiteralPath (Join-Path $docs 'sample_images') -File -ErrorAction SilentlyContinue)
    Test-That 'The picture in the PDF is saved' ($saved.Count -eq 1 -and $saved[0].Name -eq 'page001_image01.jpg')
    $size = ''
    if ($saved.Count) { $i = [System.Drawing.Image]::FromFile($saved[0].FullName); $size = "$($i.Width)x$($i.Height)"; $i.Dispose() }
    Test-That 'It keeps its full size (500 x 500)' ($size -eq '500x500')
    Test-That 'Open results folder is on' ($btnOpen.Enabled)
    Save-Window '3-finished'

    Start-Extraction
    Test-That 'A second run never overwrites the first' ((Test-Path -LiteralPath (Join-Path $docs 'sample_images_2')) -and (Test-Path -LiteralPath $saved[0].FullName))

    $nudW.Value = 600
    Start-Extraction
    Test-That 'Pictures under the minimum size are left out' (-not (Test-Path -LiteralPath (Join-Path $docs 'sample_images_3')))
    $nudW.Value = 300

    Set-Selection @($docs)
    Start-Extraction
    Test-That 'A damaged PDF is skipped and the rest still work' ($txtLog.Text -match 'SKIPPED\s+damaged\.pdf' -and $txtLog.Text -match 'OK\s+sample\.pdf')
    $form.Dispose()

    # ---- the command-line version ------------------------------------------------------------
    $cli = Join-Path $work 'cli'
    New-Item -ItemType Directory -Path $cli | Out-Null
    Copy-Item -LiteralPath $pdf -Destination $cli
    & (Join-Path $repo 'Extract-PdfImages.ps1') -Path (Join-Path $cli 'sample.pdf') -PdfImagesPath (Join-Path $repo 'poppler\pdfimages.exe') | Out-Host
    Test-That 'The command-line version saves the picture too' (@(Get-ChildItem -LiteralPath (Join-Path $cli 'sample_images') -Filter '*.jpg' -File -ErrorAction SilentlyContinue).Count -eq 1)
}
catch { Test-That ('Unexpected error: ' + $_.Exception.Message) $false }
finally {
    $env:LOCALAPPDATA = $realLocalAppData
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

$json = ConvertTo-Json -InputObject @($results)
[System.IO.File]::WriteAllText((Join-Path $OutDir 'results.json'), $json, (New-Object System.Text.UTF8Encoding($false)))
exit @($results | Where-Object { -not $_.ok }).Count
