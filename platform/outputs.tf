output "vpc_id" {
  value = aws_vpc.main.id
}

output "public_subnet_ids" {
  value = [for s in aws_subnet.public : s.id]
}

output "private_subnet_ids" {
  value = [for s in aws_subnet.private : s.id]
}

output "nat_public_ip" {
  value = aws_eip.nat.public_ip
}

output "cluster_name" {
  value = aws_eks_cluster.main.name
}

output "cluster_endpoint" {
  value = aws_eks_cluster.main.endpoint
}

output "kubeconfig_command" {
  value = "aws eks update-kubeconfig --name ${aws_eks_cluster.main.name} --region ${var.region} --profile infracringe --alias ${aws_eks_cluster.main.name}"
}

output "node_group_name" {
  value = aws_eks_node_group.default.node_group_name
}

output "db_address" {
  value = aws_db_instance.main.address
}

output "db_secret_arn" {
  description = "Secrets Manager secret with the RDS master username and password"
  value       = aws_db_instance.main.master_user_secret[0].secret_arn
}
