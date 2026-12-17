variable "vpc_cidr" {
  description = "Plage d'adresses IP du VPC"
  type        = string
}

variable "availability_zones" {
  description = "Zones de disponibilité utilisées"
  type        = list(string)
}

variable "private_subnet_cidrs" {
  description = "Plages d'adresses des sous-réseaux privés"
  type        = list(string)
}

variable "public_subnet_cidrs" {
  description = "Plages d'adresses des sous-réseaux publics"
  type        = list(string)
}

variable "cluster_name" {
  description = "Nom du cluster EKS, utilisé dans les noms et les étiquettes"
  type        = string
}

