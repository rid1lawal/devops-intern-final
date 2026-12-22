
# Loki Log Aggregation Setup

## 1. Architecture

The monitoring stack consists of:

- NGINX: Generates application access and error logs.
- Promtail: Discovers Docker containers and ships their logs.
- Loki: Receives and stores log streams.
- Grafana: Queries and visualizes logs.

## 2. Starting the Stack

Command used:

```bash
docker compose -f monitoring/docker-compose.yaml up -d
```

Verify running containers:

```bash
docker compose -f monitoring/docker-compose.yaml ps
```

Actual output:

```text
NAME       IMAGE                     COMMAND                  SERVICE    CREATED          STATUS          PORTS
grafana    grafana/grafana:13.4.0    "/run.sh"                grafana    29 minutes ago   Up 29 minutes   0.0.0.0:3000->3000/tcp, [::]:3000->3000/tcp
loki       grafana/loki:3.7.11       "/usr/bin/loki -conf…"   loki       29 minutes ago   Up 29 minutes   0.0.0.0:3100->3100/tcp, [::]:3100->3100/tcp
promtail   grafana/promtail:3.6.11   "/usr/bin/promtail -…"   promtail   29 minutes ago   Up 29 minutes   0.0.0.0:9080->9080/tcp, [::]:9080->9080/tcp
```

## 3. Log Collection Configuration

Promtail uses Docker service discovery through the Docker socket.

It discovers running containers and forwards their logs to Loki.

### Labels Applied

| Label | Description |
|---|---|
| job | Log collection job |
| container | Docker container name |
| service | Docker Compose service name, when available |

Example:

```text
{job="docker", container="nginx-app", service="app"}
```

## 4. Log Generation

Generated an HTTP 404 response intentionally:

```bash
curl -i http://localhost:8080/this-page-does-not-exist
```

Expected HTTP status:

```text
404 Not Found
```

This generates an NGINX access log entry.

## 5. LogQL Queries

### Query 1: All NGINX logs

```logql
{job="docker", container="nginx-app"}
```

Result:

```text
[22/Dec/2026:14:10:06 +0000] "GET / HTTP/1.1" 200 147 "-" "curl/8.23.0" 

[22/Dec/2026:14:09:51 +0000] "GET / HTTP/1.1" 200 147 "-" "curl/8.23.0" 

[22/Dec/2026:14:08:06 +0000] "GET /this-page-does-not-exist HTTP/1.1" 404 146 "-" "curl/8.23.0" 

[22/Dec/2026:13:53:51 +0000] "GET /this-page-does-not-exist HTTP/1.1" 404 146 "-" "curl/8.23.0" 

[22/Dec/2026:13:53:07 +0000] "GET /this-page-does-not-exist HTTP/1.1" 404 146 "-" "curl/8.23.0" 

[22/Dec/2026:13:52:00 +0000] "GET /this-page-does-not-exist HTTP/1.1" 404 146 "-" "curl/8.23.0" 
```

### Query 2: HTTP 404 responses

```logql
{job="docker", container="nginx-app"} |~ "\" 404 "
```

Result:

```text
[22/Dec/2026:14:08:06 +0000] "GET /this-page-does-not-exist HTTP/1.1" 404 146 "-" "curl/8.23.0" 

[22/Dec/2026:13:53:51 +0000] "GET /this-page-does-not-exist HTTP/1.1" 404 146 "-" "curl/8.23.0" 

[22/Dec/2026:13:53:07 +0000] "GET /this-page-does-not-exist HTTP/1.1" 404 146 "-" "curl/8.23.0" 

[22/Dec/2026:13:52:00 +0000] "GET /this-page-does-not-exist HTTP/1.1" 404 146 "-" "curl/8.23.0" 
```

## 6. Grafana Verification

Loki was configured as a Grafana data source.

Data source URL:

```text
http://loki:3100
```
