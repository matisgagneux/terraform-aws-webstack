variable "project" {
  description = "Nom du projet, préfixe des ressources"
  type        = string
}

variable "environment" {
  description = "dev ou prod"
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment doit être dev ou prod."
  }
}

variable "vpc_id" {
  description = "VPC où créer les ressources"
  type        = string
}

variable "subnet_ids" {
  description = "Subnets publics pour l'ALB et l'ASG (2 zones mini)"
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "Il faut au moins 2 subnets, sur 2 zones différentes."
  }
}

variable "ami_id" {
  description = "AMI des instances"
  type        = string
}

variable "instance_type" {
  description = "Type d'instance EC2"
  type        = string
  default     = "t3.micro"
}

variable "instance_profile_name" {
  description = "Profil IAM des instances (LabInstanceProfile dans le lab)"
  type        = string
}

variable "min_size" {
  description = "Nombre mini d'instances"
  type        = number
  default     = 2

  validation {
    condition     = var.min_size >= 2
    error_message = "min_size doit être au moins 2."
  }
}

variable "max_size" {
  description = "Nombre maxi d'instances"
  type        = number
  default     = 4
}

variable "desired_capacity" {
  description = "Nombre d'instances voulu"
  type        = number
  default     = 2
}

variable "status_message" {
  description = "Message de statut affiché sur la page"
  type        = string
  default     = "Tous les services sont opérationnels"

  validation {
    condition     = can(regex("^[^$`<>\\\\]{1,100}$", var.status_message))
    error_message = "status_message : 1 à 100 caractères, sans $ ` < > ni antislash."
  }
}
