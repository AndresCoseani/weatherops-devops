variable "cluster_name" {
  description = "Name of the disposable WeatherOps lab."
  type        = string
  default     = "weatherops-lab"

  validation {
    condition     = can(regex("^weatherops-[a-z0-9][a-z0-9-]{0,22}$", var.cluster_name))
    error_message = "Use a lowercase lab name prefixed with weatherops-."
  }
}

variable "worker_count" {
  description = "Number of k3d worker nodes in addition to the server."
  type        = number
  default     = 1

  validation {
    condition     = var.worker_count >= 0 && var.worker_count <= 3 && floor(var.worker_count) == var.worker_count
    error_message = "Choose a whole number of workers between zero and three."
  }
}

variable "http_port" {
  description = "Loopback port for HTTP traffic to the cluster."
  type        = number
  default     = 18080

  validation {
    condition     = var.http_port >= 1024 && var.http_port <= 65535 && floor(var.http_port) == var.http_port
    error_message = "Choose a valid unprivileged port for HTTP."
  }
}

variable "api_port" {
  description = "Loopback port for the Kubernetes API."
  type        = number
  default     = 16550

  validation {
    condition     = var.api_port >= 1024 && var.api_port <= 65535 && floor(var.api_port) == var.api_port
    error_message = "Choose a valid unprivileged port for the Kubernetes API."
  }
}
