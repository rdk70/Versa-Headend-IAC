variable "resolved" { type = any }

locals {
  connectivity = []
}

output "connectivity" {
  value = local.connectivity
}
