terraform {
  required_version = "~> 1.17.0"

  required_providers {
    docker = {
      source  = "registry.opentofu.org/kreuzwerker/docker"
      version = "4.6.0"
    }
  }
}

provider "docker" {}

resource "docker_network" "lab" {
  name   = var.cluster_name
  driver = "bridge"
}

module "cluster" {
  source = "../modules/k3d"

  name         = var.cluster_name
  network      = docker_network.lab.name
  network_id   = docker_network.lab.id
  worker_count = var.worker_count
  http_port    = var.http_port
  api_port     = var.api_port
}

output "cluster_name" {
  value = module.cluster.name
}

output "network_name" {
  value = docker_network.lab.name
}
