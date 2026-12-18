#Requires -Version 5.1
<#
.SYNOPSIS
  Brings up the kind Kubernetes environment on the AWS host.
.DESCRIPTION
  Provisions/refreshes the AWS resources with Terraform, ensures the EC2 host
  is running, installs the tooling, creates the kind cluster and copies a
  usable kubeconfig back to this machine.
#>
param(
  [string]$Region = "us-east-1"
)

# Native commands write progress to stderr; PS 5.1 would turn that into fatal
# errors with "Stop". We check $LASTEXITCODE explicitly instead.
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

# 1. SSH key for the cluster host (empty passphrase).
if (-not (Test-Path $keyPath)) {
  New-Item -ItemType Directory -Force (Split-Path $keyPath) | Out-Null
  cmd /c "ssh-keygen -t ed25519 -N `"`" -f $keyPath -C devops-agent -q"
  Assert-ExitCode "ssh-keygen"
}

# 2. Current public IP for the security group rules.
$adminIp = (curl.exe -s https://checkip.amazonaws.com).Trim()
if (-not $adminIp) { throw "Could not determine the public IP" }

# 3. Terraform: create/refresh base resources.
Push-Location $tfDir
try {
  terraform init -input=false
  Assert-ExitCode "terraform init"
  terraform apply -auto-approve -input=false -var "admin_cidr=$adminIp/32"
  Assert-ExitCode "terraform apply"
  $instanceId = (terraform output -raw management_instance_id).Trim()
} finally {
  Pop-Location
}

# 4. Ensure the host is running and its Elastic IP is associated.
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
if (-not $publicIp) { throw "No public IP for the cluster host" }
Write-Host "Cluster host: ubuntu@$publicIp"

# The EC2 instance can be replaced while keeping the Elastic IP, which changes
# the host key. Drop any stale entry; accept-new re-adds it below.
ssh-keygen -R $publicIp 2>$null | Out-Null

# 5. Wait for SSH.
$sshReady = $false
for ($i = 0; $i -lt 30; $i++) {
  ssh @sshOpts "ubuntu@$publicIp" "true"
  if ($LASTEXITCODE -eq 0) { $sshReady = $true; break }
  Start-Sleep -Seconds 5
}
if (-not $sshReady) { throw "SSH to $publicIp failed" }

# 6. Copy the public key and remote scripts.
scp @sshOpts "$keyPath.pub" "ubuntu@${publicIp}:.ssh/devops_agent.pub"
Assert-ExitCode "scp public key"
$remoteScripts = Get-ChildItem (Join-Path $here "remote") -Filter *.sh | ForEach-Object { $_.FullName }
scp @sshOpts @remoteScripts "ubuntu@${publicIp}:"
Assert-ExitCode "scp remote scripts"

# 7. Bootstrap tooling and create the kind cluster.
ssh @sshOpts "ubuntu@$publicIp" "chmod +x ~/bootstrap.sh ~/cluster-up.sh ~/cluster-down.sh"
Assert-ExitCode "chmod remote scripts"
ssh @sshOpts "ubuntu@$publicIp" "~/bootstrap.sh"
Assert-ExitCode "bootstrap"
ssh @sshOpts "ubuntu@$publicIp" "PUBLIC_IP=$publicIp ~/cluster-up.sh"
Assert-ExitCode "cluster creation"

# 8. Bring a kubeconfig back, pointing at the Elastic IP.
$kubeconfigPath = Join-Path $here "kubeconfig"
scp @sshOpts "ubuntu@${publicIp}:.kube/config" $kubeconfigPath
Assert-ExitCode "scp kubeconfig"
$content = Get-Content $kubeconfigPath -Raw
$content = $content -replace 'https://(127\.0\.0\.1|0\.0\.0\.0):6443', "https://${publicIp}:6443"
Set-Content -Path $kubeconfigPath -Value $content -NoNewline

Write-Host "Environment is up."
Write-Host "  kubeconfig: $kubeconfigPath  (use: `$env:KUBECONFIG='$kubeconfigPath')"
Write-Host "  tear down when finished: .\down.ps1"
exit 0
