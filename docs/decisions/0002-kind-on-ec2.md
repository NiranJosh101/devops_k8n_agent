# ADR 0002 - Kubernetes test environment: kind on a single AWS EC2 host

- Status: accepted (supersedes ADR 0001)
- Date: 2026-12-18
- Component: C1 (Kubernetes test environment)

## Context

We need a real Kubernetes cluster to investigate, break and reset, hosted on
AWS (the user does not want it on the local Windows machine). The AWS account:

- is not permitted to create load balancers (kops API exposure failed), and
- has no publicly delegated DNS zone; the domain `skyp-ops.cloud` is managed
  outside Route53 and delegating a subdomain was not possible from the
  registrar's panel.

kops 1.37 also removed gossip DNS, so a delegated Route53 zone was mandatory.
The user did not want to spend on DNS or a new domain.

## Decision

1. **Terraform** (`infra/cluster/terraform/`) provisions one EC2 host
   (`t3.large`, Ubuntu 24.04), a stable **Elastic IP**, a security group
   (SSH + Kubernetes API 6443 restricted to the admin IP) and an SSH key pair.
2. **kind** runs the cluster inside that host: 1 control plane + 2 workers,
   API bound on the host at `0.0.0.0:6443`, certificate SANs including the
   Elastic IP.
3. **The environment is ephemeral.** `up.ps1` creates the cluster, `down.ps1`
   deletes it and stops the host.

## Alternatives considered

- **kops + Route53** (ADR 0001): blocked by load balancer restrictions,
  missing DNS delegation, and the user's requirement of zero additional cost.
- **kops 1.36 + gossip DNS**: truly free, but builds on a feature removed in
  the next kops release.
- **k3s on EC2**: also viable; kind was chosen for its familiar, reproducible
  multi-node setup and easy reset.

## Consequences

- No AWS cloud-provider integration inside the cluster: `LoadBalancer`
  services will not create real ELBs; use NodePort, ingress or port-forward.
- The whole environment runs on one EC2 host (single point of failure, but the
  cluster itself has 3 kind nodes for scheduling scenarios).
- Nested containers (kind nodes inside EC2) need enough RAM/disk: 8 GiB and
  30 GiB are provisioned.
- The Elastic IP costs the same public IPv4 charge the account already paid
  for the previous auto-assigned address, and keeps the API endpoint stable
  across stop/start.
- The existing `kopsvprof.skyp-ops.cloud` Route53 zone is no longer used by
  this project and can be deleted by its owner.
