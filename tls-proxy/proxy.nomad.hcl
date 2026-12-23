variable "tls_cert" {
  type        = string
  description = "PEM certificate (contents of tls.crt)."
}

variable "tls_key" {
  type        = string
  description = "PEM private key (contents of tls.key)."
}

job "nginx-proxy" {
  datacenters = ["dc1"]
  type        = "service"

  group "edge" {
    network {
      port "https" {
        static = 8443
      }
    }

    task "nginx" {
      driver = "docker"

      config {
        image   = "nginx:1.31.11-alpine"
        command = "nginx"
        args    = ["-c", "/local/nginx.conf"]
        network_mode = "host"
      }

      resources {
        cpu    = 100
        memory = 64
      }

      template {
        destination = "secrets/tls.crt"
        data        = "${var.tls_cert}\n"
      }

      template {
        destination = "secrets/tls.key"
        perms       = "0600"
        data        = "${var.tls_key}\n"
      }

      template {
        destination   = "local/nginx.conf"
        change_mode   = "signal"
        change_signal = "SIGHUP"
        data          = <<-EOT
          worker_processes 1;
          daemon off;
          error_log /dev/stderr warn;

          events {
            worker_connections 1024;
          }

          http {
            access_log /dev/stdout;

            upstream app {
              {{- range service "nginx-app" }}
              server {{ .Address }}:{{ .Port }};
              {{- else }}
              server 127.0.0.1:1 down;
              {{- end }}
            }

            server {
              listen 8443 ssl;

              ssl_certificate     /secrets/tls.crt;
              ssl_certificate_key /secrets/tls.key;
              ssl_protocols       TLSv1.2 TLSv1.3;

              location = /healthz {
                default_type text/plain;
                return 200 "ok\n";
              }

              location / {
                proxy_pass http://app;
                proxy_set_header Host $host;
                proxy_set_header X-Forwarded-Proto $scheme;
              }
            }
          }
        EOT
      }

      service {
        name     = "nginx-proxy"
        port     = "https"
        provider = "consul"

        check {
          type            = "http"
          protocol        = "https"
          tls_skip_verify = true
          path            = "/healthz"
          interval        = "10s"
          timeout         = "2s"
        }
      }
    }
  }
}