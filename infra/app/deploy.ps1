#Requires -Version 5.1
<#
.SYNOPSIS
  Syncs the sample app to the cluster host and deploys it.
#>
param(
  [string]$Region = "us-east-1"
)

$ErrorActionPreference = "Continue"

$here = $PSScriptRoot
$tfDir = Join-Path $here "..\cluster\terraform"
$keyPath = Join-Path $HOME ".ssh\devops_agent"
$sshOpts = @(
  "-i", $keyPath,
  "-o", "StrictHostKeyChecking=accept-new",
  "-o", "ConnectTimeout=5",
  "-o", "BatchMode=yes"
)

Push-Location $tfDir
try {
  $publicIp = (terraform output -raw management_public_ip).Trim()
} finally {
  Pop-Location
}
if (-not $publicIp) { throw "No cluster host public IP (run infra\cluster\up.ps1 first)" }

ssh @sshOpts "ubuntu@$publicIp" "rm -rf ~/app"
if ($LASTEXITCODE -ne 0) { throw "ssh failed" }

scp @sshOpts -r $here "ubuntu@${publicIp}:~/app"
if ($LASTEXITCODE -ne 0) { throw "scp failed" }

ssh @sshOpts "ubuntu@$publicIp" "cd ~/app && chmod +x *.sh && ./deploy.sh"
if ($LASTEXITCODE -ne 0) { throw "deploy failed" }

exit 0
