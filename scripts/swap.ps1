<#
.SYNOPSIS
  Swap the staging slot into production (and production into staging).

.DESCRIPTION
  Default: a single-step swap. App Service warms up the source slot (using
  WEBSITE_SWAP_WARMUP_PING_PATH), then redirects traffic. No restart of the
  new production app is seen by users.

  -Preview  : "swap with preview" phase 1. Production settings are applied to the
              staging slot so you can test the app with production config; nothing
              is live yet. Follow up with -Complete or -Cancel.
  -Complete : phase 2 of swap with preview - finish the swap.
  -Cancel   : abandon a swap with preview.

  ROLLBACK = run this script again. The previous production code is sitting in the
  staging slot after a swap, so swapping back restores it instantly.
#>
[CmdletBinding(DefaultParameterSetName = 'Swap')]
param(
    [Parameter(ParameterSetName = 'Preview')][switch]$Preview,
    [Parameter(ParameterSetName = 'Complete')][switch]$Complete,
    [Parameter(ParameterSetName = 'Cancel')][switch]$Cancel,
    [string]$ResourceGroup,
    [string]$WebAppName,
    [string]$Slot = 'staging'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $ResourceGroup) { $ResourceGroup = terraform "-chdir=$root" output -raw resource_group_name }
if (-not $WebAppName)    { $WebAppName    = terraform "-chdir=$root" output -raw web_app_name }

$action = 'swap'
if ($Preview)  { $action = 'preview' }
if ($Complete) { $action = 'swap' }
if ($Cancel)   { $action = 'reset' }

Write-Host "==> az webapp deployment slot swap (action=$action): $Slot <-> production" -ForegroundColor Cyan
az webapp deployment slot swap --resource-group $ResourceGroup --name $WebAppName `
    --slot $Slot --target-slot production --action $action
if ($LASTEXITCODE -ne 0) { throw 'slot swap failed' }

Write-Host "==> Done. Run ./scripts/status.ps1 to confirm." -ForegroundColor Green
