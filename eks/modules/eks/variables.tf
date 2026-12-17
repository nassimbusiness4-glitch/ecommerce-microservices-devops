variable "cluster_name" {
  description = "Nom du cluster EKS"
  type        = string
}

variable "cluster_version" {
  description = "Version de Kubernetes"
  type        = string
}

variable "vpc_id" {
  description = "Identifiant du VPC du cluster"
  type        = string
}

variable "subnet_ids" {
  description = "Sous-réseaux privés du cluster et des nœuds"
  type        = list(string)
}

variable "node_groups" {
  description = "Configuration des groupes de nœuds"
  type = map(object({
    instance_types = list(string)
    capacity_type  = string
    scaling_config = object({
      desired_size = number
      max_size     = number
      min_size     = number
    })
  }))
}
