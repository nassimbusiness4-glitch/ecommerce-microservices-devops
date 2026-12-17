output "cluster_endpoint" {
  description = "Adresse de l'API du control plane"
  value       = aws_eks_cluster.main.endpoint
}

output "cluster_name" {
  description = "Nom du cluster EKS"
  value       = aws_eks_cluster.main.name
}
