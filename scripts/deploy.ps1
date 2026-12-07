<#
.SYNOPSIS
  Build one of the sample apps (blue or green) and zip-deploy it to an App Service slot.

.EXAMPLE
  ./scripts/deploy.ps1 -App blue  -Slot production
  ./scripts/deploy.ps1 -App green -Slot staging

.NOTES
  Resource group / web app / slot names default to the Terraform outputs, so run
  this from a folder where `terraform apply` has already been done.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('blue', 'green')][string]$App,
    [ValidateSet('production', 'staging')][string]$Slot = 'staging',
    [string]$ResourceGroup,
    [string]$WebAppName
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

if (-not $ResourceGroup) { $ResourceGroup = terraform "-chdir=$root" output -raw resource_group_name }
if (-not $WebAppName)    { $WebAppName    = terraform "-chdir=$root" output -raw web_app_name }

$project = Get-ChildItem (Join-Path $root "apps/$App") -Filter *.csproj | Select-Object -First 1
$publish = Join-Path $root "artifacts/$App/publish"
$zip     = Join-Path $root "artifacts/$App/$App.zip"

Write-Host "==> Publishing $App app" -ForegroundColor Cyan
if (Test-Path $publish) { Remove-Item $publish -Recurse -Force }
dotnet publish $project.FullName -c Release -o $publish --nologo
if ($LASTEXITCODE -ne 0) { throw 'dotnet publish failed' }

if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path (Join-Path $publish '*') -DestinationPath $zip

Write-Host "==> Deploying $App to '$WebAppName' ($Slot slot)" -ForegroundColor Cyan
$azArgs = @('webapp', 'deploy', '--resource-group', $ResourceGroup, '--name', $WebAppName,
          '--src-path', $zip, '--type', 'zip')
if ($Slot -ne 'production') { $azArgs += @('--slot', $Slot) }
az @azArgs
if ($LASTEXITCODE -ne 0) { throw 'az webapp deploy failed' }

Write-Host "==> Done. Run ./scripts/status.ps1 to see what each slot is serving." -ForegroundColor Green
