$ErrorActionPreference = 'Stop'

$packageRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$temporaryRoot = [System.IO.Path]::GetTempPath()
$classesPath = Join-Path $temporaryRoot (
  'documentapp-ocr-lifecycle-contract-' + [guid]::NewGuid().ToString('N')
)
$javaPackage = 'io\paratoner\flutter_tesseract_ocr'
$sessionSource = Join-Path $packageRoot "android\src\main\java\$javaPackage\TesseractSession.java"
$workerSource = Join-Path $packageRoot "android\src\main\java\$javaPackage\OcrNativeWorker.java"
$testSource = Join-Path $packageRoot "android\src\testHarness\java\$javaPackage\TesseractOcrLifecycleContractTest.java"

New-Item -ItemType Directory -Path $classesPath | Out-Null
try {
  & javac -encoding UTF-8 -d $classesPath $sessionSource $workerSource $testSource
  if ($LASTEXITCODE -ne 0) { throw "javac failed with exit code $LASTEXITCODE" }
  & java -cp $classesPath io.paratoner.flutter_tesseract_ocr.TesseractOcrLifecycleContractTest
  if ($LASTEXITCODE -ne 0) { throw "Lifecycle contract tests failed with exit code $LASTEXITCODE" }
}
finally {
  $resolvedClassesPath = [System.IO.Path]::GetFullPath($classesPath)
  $resolvedTemporaryRoot = [System.IO.Path]::GetFullPath($temporaryRoot)
  if (-not $resolvedClassesPath.StartsWith(
      $resolvedTemporaryRoot,
      [System.StringComparison]::OrdinalIgnoreCase
    )) {
    throw "Refusing to remove a test output directory outside the temp root: $resolvedClassesPath"
  }
  Remove-Item -LiteralPath $resolvedClassesPath -Recurse -Force
}
