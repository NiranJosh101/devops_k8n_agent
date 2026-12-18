#Requires -Version 5.1
<#
.SYNOPSIS
  Deletes the kind cluster and stops the AWS host.
.DESCRIPTION
  Starts the EC2 host if needed, deletes the kind cluster, and stops the host
  again. Use -Full to also destroy the Terraform-managed AWS resources.
#>
param(
  [string]$Region = "us-east-1",
  [switch]$Full
)

$ErrorActionPreference = "Continue"

$here = $PSScriptRoot
$tfDir = Join-Path $here "terraform"
$keyPath = Join-Path $HOME ".ssh\devops_agent"
$sshOpts = @(
  "-i", $keyPath,
  "-o", "StrictHostKeyChecking=accept-new",
  "-o", "ConnectTimeout=5",
  "-o", "BatchMode=yes"
)

function Assert-ExitCode {
  param([string]$What)
  if ($LASTEXITCODE -ne 0) { throw "$What failed (exit code $LASTEXITCODE)" }
}

Push-Location $tfDir
try {
  $instanceId = $null
  try { $instanceId = (terraform output -raw management_instance_id 2>$null).Trim() } catch { }
  if (-not $instanceId -or $instanceId -eq "None") {
    Write-Host "No cluster host in Terraform state; nothing to do."
    exit 0
  }
} finally {
  Pop-Location
}

# Ensure the host is running so the cluster can be deleted from it.
$state = aws ec2 describe-instances --region $Region --instance-ids $instanceId `
  --query "Reservations[0].Instances[0].State.Name" --output text
Assert-ExitCode "describe instance"
if ($state -ne "running") {
  Write-Host "Starting cluster host $instanceId ..."
  aws ec2 start-instances --region $Region --instance-ids $instanceId | Out-Null
  Assert-ExitCode "start instance"
  aws ec2 wait instance-running --region $Region --instance-ids $instanceId
  Assert-ExitCode "wait instance-running"
  aws ec2 wait instance-status-ok --region $Region --instance-ids $instanceId
  Assert-ExitCode "wait instance-status-ok"

  # A stop/start can drop the Elastic IP association; reconcile it.
  Push-Location $tfDir
  try {
    $adminIp = (curl.exe -s https://checkip.amazonaws.com).Trim()
    terraform apply -auto-approve -input=false -var "admin_cidr=$adminIp/32" | Out-Null
    Assert-ExitCode "terraform apply (post-start)"
  } finally {
    Pop-Location
  }
}

Push-Location $tfDir
try {
  $publicIp = (terraform output -raw management_public_ip).Trim()
} finally {
  Pop-Location
}

# The EC2 instance can be replaced while keeping the Elastic IP.
ssh-keygen -R $publicIp 2>$null | Out-Null

ssh @sshOpts "ubuntu@$publicIp" "~/cluster-down.sh"
Assert-ExitCode "cluster teardown"

if ($Full) {
  Push-Location $tfDir
  try {
    terraform destroy -auto-approve -input=false
    Assert-ExitCode "terraform destroy"
  } finally {
    Pop-Location
  }
  Write-Host "AWS resources destroyed."
} else {
  aws ec2 stop-instances --region $Region --instance-ids $instanceId | Out-Null
  Assert-ExitCode "stop instance"
  Write-Host "kind cluster deleted; EC2 host stopped."
}
exit 0
