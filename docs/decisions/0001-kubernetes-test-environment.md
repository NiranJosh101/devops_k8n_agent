# ADR 0001 - Kubernetes test environment: ephemeral kops cluster on AWS

- Status: superseded by ADR 0002
- Date: 2026-12-18
- Component: C1 (Kubernetes test environment)

## Context

The agent needs a real Kubernetes cluster it can investigate, break on purpose
and reset. The development machine is Windows and must not host the cluster.
An AWS account with free-tier credits is available.

## Decision

1. **Host the cluster on AWS** using **kops**, named
   `devops-agent.skyp-ops.cloud` in the public Route53 zone `skyp-ops.cloud`
   (created by Terraform). Gossip DNS was removed in kops 1.37, so a real
   DNS zone is required for node bootstrap.
2. **Terraform provisions the base resources** (`infra/cluster/terraform/`):
   management EC2 instance, IAM role/instance profile, security group, SSH key
   pair and the S3 bucket holding kops state. kops creates the cluster itself.
3. **The cluster is ephemeral.** `up.ps1` creates it, `down.ps1` deletes it and
   stops the management instance. Nothing runs between sessions.
4. Topology: 1 control plane (`t3.medium`) + 2 workers (`t3.small`),
   Calico CNI (NetworkPolicy), 12 GiB volumes, region `us-east-1`.
5. **The API is exposed through `spec.api.dns`** (direct DNS to the
   control-plane node) instead of an ELB/NLB: this AWS account is not permitted
   to create load balancers.

## Alternatives considered

- **Local kind/minikube on Docker Desktop**: free and fast, but the user
  explicitly does not want the cluster running locally.
- **EKS**: managed control plane, but ~$73/month for the control plane alone;
  does not fit the free-tier budget.
- **k3s on a single EC2 instance**: cheapest and simplest, but less
  production-like than kops and offers a single node.
- **kops without Terraform**: would require manual console/CLI setup of the
  management instance, IAM and state bucket, which is not reproducible.

## Consequences

- A working session starts with ~15-20 minutes of cluster creation and ends
  with teardown; work is batched per session.
- Cost while up is roughly $0.12/hour, near zero while down.
- The vCPU quota is 8; the plan uses all 8 during a session. If creation fails,
  request a quota increase.
- The management instance IAM role currently uses `AdministratorAccess`
  (lab trade-off). This is hardening debt for Component 11.
- Cluster specs are exported to `infra/cluster/kops-specs/` so the cluster can
  be recreated deterministically.
