variable "image_repository" {
  type        = string
  description = "Image repository on GHCR (must be lowercase)."
  default     = "ghcr.io/rid1lawal/devops-intern-final"
}

variable "image_tag" {
  type        = string
  description = "Image tag to deploy: a commit SHA, or latest."
  default     = "latest"
}

job "nginx-app" {
    datacenters = ["dc1"]
    type = "service"

    group "app" {
    count = 2

    network {
      port "http" {
        to = 8080
      }
    }

    update {
      max_parallel     = 1
      min_healthy_time = "10s"
      healthy_deadline = "2m"
      auto_revert      = true
    }

    restart {
      attempts = 3
      interval = "5m"
      delay    = "15s"
      mode     = "fail"
    }

    reschedule {
      delay          = "30s"
      delay_function = "exponential"
      max_delay      = "10m"
      unlimited      = true
    }

    task "nginx" {
      driver = "docker"

      config {
        image = "${var.image_repository}:${var.image_tag}"
        ports = ["http"]
      }

      resources {
        cpu    = 100
        memory = 64
      }

      service {
        name     = "nginx-app"
        port     = "http"
        provider = "consul"
        tags     = ["app"]

        check {
          name     = "nginx-app-healthz"
          type     = "http"
          path     = "/healthz"
          interval = "10s"
          timeout  = "2s"
        }
      }
    }
  }
}
