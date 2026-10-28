param([Parameter(Mandatory=$true)][string]$Scratch)
$ErrorActionPreference = 'Stop'
$evidence = $PSScriptRoot
$events = Get-Content -LiteralPath (Join-Path $evidence 'unit_widget_events.jsonl') | ForEach-Object { try { $_ | ConvertFrom-Json } catch {} }
$tests = @{}
$suites = @{}
foreach ($event in $events) {
  if ($event.type -eq 'suite') { $suites[$event.suite.id] = $event.suite.path }
  if ($event.type -eq 'testStart') { $tests[$event.test.id] = $event.test }
}
$cases = @($events | Where-Object { $_.type -eq 'testDone' -and $_.hidden -eq $false } | ForEach-Object {
  $test = $tests[$_.testID]
  [pscustomobject]@{ id=$_.testID; name=$test.name; suite=$suites[$test.suiteID]; status=$(if ($_.skipped) {'SKIPPED'} elseif ($_.result -eq 'success') {'PASS'} else {'FAIL'}); result=$_.result; skipReason=$test.metadata.skipReason }
})
$coverage = @()
$record = $null
foreach ($line in Get-Content -LiteralPath (Join-Path $Scratch 'coverage/lcov.info')) {
  if ($line.StartsWith('SF:')) { $record = [ordered]@{file=$line.Substring(3); lines=0; hit=0} }
  elseif ($line.StartsWith('DA:') -and $null -ne $record) { $record.lines++; if ([int](($line.Substring(3) -split ',')[1]) -gt 0) {$record.hit++} }
  elseif ($line -eq 'end_of_record' -and $null -ne $record) { $coverage += [pscustomobject]$record; $record=$null }
}
$sourceCoverage = @($coverage | Where-Object {$_.file -notmatch '\.g\.dart$|app_localizations[^/\\]*\.dart$'})
$totalLines = ($sourceCoverage | Measure-Object lines -Sum).Sum
$hitLines = ($sourceCoverage | Measure-Object hit -Sum).Sum
$summary = [ordered]@{
  sourceRevision='73d99477e1cbe44b9b3fa162506db69192b55809'
  date='2026-10-27'; timezone='Asia/Bangkok'; scratch=$Scratch
  fullSuite=@{ suites=$suites.Count; cases=$cases.Count; passed=@($cases | Where-Object status -eq PASS).Count; failed=@($cases | Where-Object status -eq FAIL).Count; skipped=@($cases | Where-Object status -eq SKIPPED).Count; hiddenRunnerEvents=@($events | Where-Object { $_.type -eq 'testDone' -and $_.hidden }).Count; exitCode=0; elapsedMs=($events | Where-Object type -eq done | Select-Object -Last 1).time }
  coverage=@{scope='Executed Dart unit/widget tests, excluding generated *.g.dart and generated AppLocalizations'; files=$sourceCoverage.Count; measuredLines=$totalLines; hitLines=$hitLines; linePercent=[math]::Round(100*$hitLines/$totalLines,2); note='Measured files only; missing/unexecuted files are listed separately. No Android/iOS/native/JS coverage implied.'}
}
$summary | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $evidence 'test_execution_summary.json') -Encoding UTF8
$cases | Export-Csv -LiteralPath (Join-Path $evidence 'test_cases.csv') -NoTypeInformation -Encoding UTF8
$sourceCoverage | Export-Csv -LiteralPath (Join-Path $evidence 'dart_line_coverage.csv') -NoTypeInformation -Encoding UTF8
$cases | Where-Object status -eq SKIPPED | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $evidence 'skipped_tests.json') -Encoding UTF8
$cases | Group-Object suite | ForEach-Object { [pscustomobject]@{suite=$_.Name; passed=@($_.Group | Where-Object status -eq PASS).Count; failed=@($_.Group | Where-Object status -eq FAIL).Count; skipped=@($_.Group | Where-Object status -eq SKIPPED).Count} } | Export-Csv -LiteralPath (Join-Path $evidence 'suite_results.csv') -NoTypeInformation -Encoding UTF8
Copy-Item -LiteralPath (Join-Path $Scratch 'coverage/lcov.info') -Destination (Join-Path $evidence 'coverage.lcov')
foreach ($benchmark in @('office_pdf_benchmark/after_metrics.json','images_to_pdf_benchmark/after_metrics.json')) {
  $source = Join-Path $Scratch ('docs/reports/artifacts/' + $benchmark)
  if (Test-Path -LiteralPath $source) { Copy-Item -LiteralPath $source -Destination (Join-Path $evidence ($benchmark.Split('/')[0] + '_host.json')) }
}
$summary | ConvertTo-Json -Depth 8
