variable "name" {
  type = string
}

variable "network" {
  type = string
}

variable "network_id" {
  type = string
}

variable "worker_count" {
  type = number
}

variable "http_port" {
  type = number
}

variable "api_port" {
  type = number
}

resource "terraform_data" "cluster" {
  triggers_replace = {
    name         = var.name
    network      = var.network
    network_id   = var.network_id
    worker_count = var.worker_count
    http_port    = var.http_port
    api_port     = var.api_port
    image        = "docker.io/rancher/k3s:v1.35.5-k3s1"
  }

  lifecycle {
    precondition {
      condition     = var.http_port != var.api_port
      error_message = "The HTTP and Kubernetes API ports must be different."
    }
  }

  provisioner "local-exec" {
    command = "k3d cluster create ${self.triggers_replace.name} --servers 1 --agents ${self.triggers_replace.worker_count} --network ${self.triggers_replace.network} --image ${self.triggers_replace.image} --api-port 127.0.0.1:${self.triggers_replace.api_port} --port 127.0.0.1:${self.triggers_replace.http_port}:80@loadbalancer --wait --timeout 240s --kubeconfig-update-default=false --kubeconfig-switch-context=false"
  }

  provisioner "local-exec" {
    when    = destroy
    command = "k3d cluster delete ${self.triggers_replace.name}"
  }
}

output "name" {
  value = terraform_data.cluster.triggers_replace.name
}
