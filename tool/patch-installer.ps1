# Patches the Inno Setup loader manifest from asInvoker to requireAdministrator.
#
# Inno Setup 7 ships its setup loader with an asInvoker manifest and requests
# elevation only after extracting itself to %TEMP%. Machines whose security
# software blocks the unelevated loader from creating %TEMP%\is-*.tmp fail
# with "error 5 access denied" before the UAC prompt ever shows. Asking for
# elevation in the manifest makes Windows elevate before any code runs.
#
# The patch keeps the manifest byte length identical so the loader offset
# table and appended setup data stay at their original file offsets.
param(
  [Parameter(Mandatory = $true)]
  [string]$Path
)

$old =
  '<requestedExecutionLevel level="asInvoker"' + (' ' * 12) + 'uiAccess="false"/>'
$new =
  '<requestedExecutionLevel level="requireAdministrator"' + ' ' +
  'uiAccess="false"/>'
if ($old.Length -ne $new.Length) {
  throw 'manifest patch must keep the same byte length'
}

$bytes = [System.IO.File]::ReadAllBytes($Path)
$latin = [System.Text.Encoding]::GetEncoding(28591)
$text = $latin.GetString($bytes)
$index = $text.IndexOf($old, [System.StringComparison]::Ordinal)
if ($index -lt 0) {
  throw "asInvoker manifest not found in $Path"
}
if ($text.IndexOf($old, $index + 1, [System.StringComparison]::Ordinal) -ge 0) {
  throw "multiple asInvoker manifests found in $Path"
}

$patched = $text.Substring(0, $index) + $new + $text.Substring($index + $old.Length)
[System.IO.File]::WriteAllBytes($Path, $latin.GetBytes($patched))
Write-Host "patched manifest to requireAdministrator: $Path"
