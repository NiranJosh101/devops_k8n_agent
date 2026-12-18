# Component 1 - Kubernetes test environment

Hosted on AWS. Terraform provisions the EC2 host (plus Elastic IP and security
group); kind runs a multi-node Kubernetes cluster inside it. The cluster is
ephemeral: bring it up for a working session, delete it afterwards.

## Layout

```
terraform/          AWS resources (EC2 host, Elastic IP, security group, key pair)
remote/             scripts executed on the EC2 host
up.ps1              start a session (Terraform apply + kind create)
down.ps1            end a session (kind delete + stop host; -Full destroys AWS resources)
kubeconfig          generated kubeconfig (gitignored)
```

## Topology

- EC2 `t3.large` (8 GiB) Ubuntu 24.04 host with a stable Elastic IP.
- kind cluster `devops-agent`: 1 control plane + 2 workers.
- Kubernetes API on `https://<elastic-ip>:6443`, restricted to your IP.
- Docker inside the host runs the kind nodes as containers.

## Prerequisites

- AWS CLI configured (`aws sts get-caller-identity`)
- Terraform >= 1.9
- An AWS billing alarm / budget for the account

## First-time setup

```powershell
cd infra\cluster
.\up.ps1
```

## Normal session

```powershell
cd infra\cluster
.\up.ps1        # start host, create cluster (~5 min)
# ... work ...
.\down.ps1      # delete cluster, stop host
```

Use the generated kubeconfig locally:

```powershell
$env:KUBECONFIG = "C:\Users\USER\Desktop\devops_agent\infra\cluster\kubeconfig"
kubectl get nodes
```

## Cost

While up: ~$0.10/hour (t3.large + public IPv4 + EBS).
While down: a few cents/month (EBS volume + Elastic IP).

## Troubleshooting

- **SSH/API denied**: your public IP changed; re-run `up.ps1` (it refreshes the security group).
- **kind nodes not ready**: `docker ps`, `kubectl get pods -A`, `journalctl -u docker`.
- **Disk pressure**: `docker system df`, then `docker system prune`.
- **API unreachable from Windows**: confirm the Elastic IP has not changed and that port 6443 is allowed from your IP.
