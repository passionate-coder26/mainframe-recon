param(
    [string]$UserId = "Z72304",
    [string]$OutDir = ".\reports",
    [switch]$Open
)

if (-not (Get-Command zowe -ErrorAction SilentlyContinue)) {
    Write-Error "Zowe CLI ('zowe') was not found in PATH."
    exit 1
}

function Read-LinesOrEmpty([string]$path) {
    if (Test-Path $path) {
        return @(Get-Content $path | ForEach-Object { $_.TrimEnd() } | Where-Object { $_ -ne "" })
    }
    return @()
}

function Find-EdgeExecutable {
    $cmd = Get-Command msedge -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $candidates = @(
        "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
        "C:\Program Files\Microsoft\Edge\Application\msedge.exe"
    )
    foreach ($p in $candidates) {
        if (Test-Path $p) { return $p }
    }
    return $null
}

function Convert-ReportToPdf([string]$txtPath, [string]$pdfPath, [string]$uid) {
    $edgePath = Find-EdgeExecutable
    if (-not $edgePath) {
        Write-Warning "Microsoft Edge not found; skipping PDF generation."
        return $false
    }

    $absTxt  = [System.IO.Path]::GetFullPath($txtPath)
    $absPdf  = [System.IO.Path]::GetFullPath($pdfPath)
    $absHtml = [System.IO.Path]::ChangeExtension($absTxt, ".tmp.html")

    $rawText = (Get-Content -Path $absTxt -Raw) -replace "`r`n", "`n"
    $encoded = [System.Net.WebUtility]::HtmlEncode($rawText.TrimEnd())

    $html = @"
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<title>Mainframe Reconciliation Report ($uid)</title>
<style>
  @page { size: A4; margin: 16mm; }
  body {
    font-family: "Segoe UI", Arial, sans-serif;
    color: #1e293b;
    margin: 0;
    padding: 0;
  }
  .header {
    border-bottom: 2px solid #0f172a;
    padding-bottom: 8px;
    margin-bottom: 14px;
  }
  .header h1 {
    font-size: 16px;
    margin: 0 0 4px 0;
    color: #0f172a;
  }
  .header .meta {
    font-size: 11px;
    color: #475569;
  }
  pre {
    font-family: "Consolas", "Courier New", monospace;
    font-size: 11.5px;
    line-height: 1.45;
    background: #f8fafc;
    border: 1px solid #cbd5e1;
    border-radius: 6px;
    padding: 14px 16px;
    white-space: pre-wrap;
    margin: 0;
  }
</style>
</head>
<body>
  <div class="header">
    <h1>IBM Mainframe (z/OS) &mdash; Automated Data Reconciliation Report</h1>
    <div class="meta">TSO User ID: $uid &bull; Dataset: $uid.RECON.REPORT &bull; Exported: $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")</div>
  </div>
  <pre>$encoded</pre>
</body>
</html>
"@

    Set-Content -Path $absHtml -Value $html -Encoding UTF8
    $htmlUri = [Uri]::new($absHtml).AbsoluteUri

    $args = @(
        "--headless=new",
        "--disable-gpu",
        "--no-pdf-header-footer",
        "--print-to-pdf=`"$absPdf`"",
        "`"$htmlUri`""
    )
    $proc = Start-Process -FilePath $edgePath -ArgumentList $args -Wait -NoNewWindow -PassThru
    Remove-Item $absHtml -ErrorAction SilentlyContinue

    return ($proc.ExitCode -eq 0 -and (Test-Path $absPdf))
}

New-Item -ItemType Directory -Path $OutDir -Force | Out-Null

$timestamp     = Get-Date -Format "yyyyMMdd_HHmmss"
$reportFile    = Join-Path $OutDir "recon_report_$timestamp.txt"
$latestFile    = Join-Path $OutDir "recon_report_latest.txt"
$pdfFile       = Join-Path $OutDir "recon_report_$timestamp.pdf"
$latestPdfFile = Join-Path $OutDir "recon_report_latest.pdf"

$hostReport = "$UserId.RECON.REPORT"
Write-Host "Checking for consolidated report dataset $hostReport ..."
& zowe zos-files download data-set "$hostReport" -f "$reportFile" 2>$null

if ($LASTEXITCODE -eq 0 -and (Test-Path $reportFile)) {
    Copy-Item $reportFile $latestFile -Force
    Write-Host "Downloaded TXT report : $reportFile"
}
else {
    Write-Host "$hostReport not found (ISPF Option 9 not run yet). Building report from output datasets..."
    $tmpMatched = Join-Path $OutDir "_tmp_matched.txt"
    $tmpUnmatch = Join-Path $OutDir "_tmp_unmatch.txt"
    $tmpErrors  = Join-Path $OutDir "_tmp_errors.txt"
    $tmpIn1     = Join-Path $OutDir "_tmp_in1.txt"
    $tmpIn2     = Join-Path $OutDir "_tmp_in2.txt"

    & zowe zos-files download data-set "$UserId.RECON.IN1" -f "$tmpIn1" 2>$null | Out-Null
    & zowe zos-files download data-set "$UserId.RECON.IN2" -f "$tmpIn2" 2>$null | Out-Null
    & zowe zos-files download data-set "$UserId.RECON.MATCHED" -f "$tmpMatched" 2>$null | Out-Null
    & zowe zos-files download data-set "$UserId.RECON.UNMATCH" -f "$tmpUnmatch" 2>$null | Out-Null
    & zowe zos-files download data-set "$UserId.RECON.ERRORS" -f "$tmpErrors" 2>$null | Out-Null

    $in1     = Read-LinesOrEmpty $tmpIn1
    $in2     = Read-LinesOrEmpty $tmpIn2
    $matched = Read-LinesOrEmpty $tmpMatched
    $unmatch = Read-LinesOrEmpty $tmpUnmatch
    $errors  = Read-LinesOrEmpty $tmpErrors

    $lines = @(
        ("=" * 68),
        "AUTOMATED DATA RECONCILIATION REPORT ($UserId)",
        ("GENERATED : " + (Get-Date -Format "yyyy-MM-dd HH:mm:ss")),
        ("=" * 68),
        "SUMMARY STATISTICS",
        ("  INPUT FILE 1 RECORDS : " + $in1.Count),
        ("  INPUT FILE 2 RECORDS : " + $in2.Count),
        ("  MATCHED RECORDS      : " + $matched.Count),
        ("  UNMATCHED RECORDS    : " + $unmatch.Count),
        ("  ERROR RECORDS        : " + $errors.Count),
        ("-" * 68),
        "[1] MATCHED RECORDS"
    )
    $lines += if ($matched.Count -gt 0) { $matched | ForEach-Object { "  $_" } } else { @("  (NONE)") }
    $lines += @("-" * 68, "[2] UNMATCHED RECORDS")
    $lines += if ($unmatch.Count -gt 0) { $unmatch | ForEach-Object { "  $_" } } else { @("  (NONE)") }
    $lines += @("-" * 68, "[3] ERROR RECORDS")
    $lines += if ($errors.Count -gt 0) { $errors | ForEach-Object { "  $_" } } else { @("  (NONE)") }
    $lines += @("=" * 68, "END OF RECONCILIATION REPORT")

    $lines | Set-Content -Path $reportFile -Encoding ASCII
    Copy-Item $reportFile $latestFile -Force
    Remove-Item $tmpIn1, $tmpIn2, $tmpMatched, $tmpUnmatch, $tmpErrors -ErrorAction SilentlyContinue
    Write-Host "Generated TXT report  : $reportFile"
}

Write-Host "Latest TXT copy       : $latestFile"

if (Convert-ReportToPdf -txtPath $reportFile -pdfPath $pdfFile -uid $UserId) {
    Copy-Item $pdfFile $latestPdfFile -Force
    Write-Host "Generated PDF report  : $pdfFile"
    Write-Host "Latest PDF copy       : $latestPdfFile"
    if ($Open) {
        Start-Process $latestPdfFile
    }
}
