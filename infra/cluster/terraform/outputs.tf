output "management_instance_id" {
  description = "Instance ID of the Kubernetes cluster host."
  value       = aws_instance.management.id
}

output "management_public_ip" {
  description = "Stable public IP (Elastic IP) of the cluster host."
  value       = aws_eip.management.public_ip
}

output "ssh_target" {
  description = "SSH user and host of the cluster host."
  value       = "ubuntu@${aws_eip.management.public_ip}"
}
