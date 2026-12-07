<#
.SYNOPSIS
  Show which app (blue/green, which version) each slot is currently serving.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot

$targets = [ordered]@{
    production = terraform "-chdir=$root" output -raw production_url
    staging    = terraform "-chdir=$root" output -raw staging_url
}

$rows = foreach ($name in $targets.Keys) {
    try {
        $info = Invoke-RestMethod "$($targets[$name])/api/info" -TimeoutSec 30
        [pscustomobject]@{ Slot = $name; Color = $info.color; Version = $info.version
                           SlotName = $info.slot; Url = $targets[$name] }
    }
    catch {
        [pscustomobject]@{ Slot = $name; Color = '(no response)'; Version = ''
                           SlotName = ''; Url = $targets[$name] }
    }
}
$rows | Format-Table -AutoSize
