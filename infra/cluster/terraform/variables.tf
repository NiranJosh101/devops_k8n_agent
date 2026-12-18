variable "region" {
  description = "AWS region for all resources."
  type        = string
  default     = "us-east-1"
}

variable "project" {
  description = "Name prefix used for AWS resources."
  type        = string
  default     = "devops-agent"
}

variable "instance_type" {
  description = "Instance type of the Kubernetes cluster host."
  type        = string
  default     = "t3.large"
}

variable "admin_cidr" {
  description = "CIDR allowed to reach SSH and the Kubernetes API, e.g. 203.0.113.5/32."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0))
    error_message = "admin_cidr must be valid CIDR, e.g. 203.0.113.5/32."
  }
}

variable "ssh_public_key_path" {
  description = "Path to the SSH public key registered for the cluster host."
  type        = string
  default     = "~/.ssh/devops_agent.pub"
}

variable "root_volume_size" {
  description = "Root EBS volume size (GiB) for the cluster host."
  type        = number
  default     = 30
}
