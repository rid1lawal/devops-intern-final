## Extension: reverse proxy with TLS

A second NGINX runs as its own Nomad job (`tls-proxy/proxy.nomad.hcl`). It terminates TLS on port 8443 with a self-signed certificate and forwards requests to the application. It registers itself in Consul as `nginx-proxy`, and it finds the application through Consul as well: its config is a Nomad template that lists the healthy `nginx-app` instances, so nothing is hardcoded even though the app's ports are dynamic.

```
 client ──HTTPS :8443──▶ nginx-proxy ──HTTP──▶ nginx-app instances
                              │                       ▲
                              └─ registers ─▶ Consul ◀┘ looked up by the proxy's template
```

### Run it

Requires `nginx-app` already running and healthy in Nomad, and port 8443 free.

```sh
# 1. Self-signed certificate (valid for localhost and 127.0.0.1)
mkdir -p tls-proxy/certs
openssl req -x509 -newkey rsa:2048 -sha256 -days 365 -nodes \
  -keyout tls-proxy/certs/tls.key -out tls-proxy/certs/tls.crt \
  -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost,IP:127.0.0.1"

# 2. Deploy
nomad job run \
  -var "tls_cert=$(cat tls-proxy/certs/tls.crt)" \
  -var "tls_key=$(cat tls-proxy/certs/tls.key)" \
  tls-proxy/proxy.nomad.hcl


==> 2026-12-23T14:31:41+01:00: Monitoring evaluation "80698066"
    2026-12-23T14:31:41+01:00: Evaluation triggered by job "nginx-proxy"
    2026-12-23T14:31:41+01:00: Allocation "1ce9e9f4" created: node "ee224dc0", group "edge"
    2026-12-23T14:31:42+01:00: Evaluation within deployment: "a20f059f"
    2026-12-23T14:31:42+01:00: Evaluation status changed: "pending" -> "complete"
==> 2026-12-23T14:31:42+01:00: Evaluation "80698066" finished with status "complete"
==> 2026-12-23T14:31:42+01:00: Monitoring deployment "a20f059f"
  ✓ Deployment "a20f059f" successful

    2026-12-23T14:32:05+01:00
    ID          = a20f059f
    Job ID      = nginx-proxy
    Job Version = 1
    Status      = successful
    Description = Deployment completed successfully

    Deployed
    Task Group  Desired  Placed  Healthy  Unhealthy  Progress Deadline
    edge        1        1       1        0          2026-12-23T14:42:04+01:00
```

### Evidence

```sh
curl --cacert tls-proxy/certs/tls.crt -i https://localhost:8443/healthz

HTTP/1.1 200 OK
Server: nginx/1.31.11
Date: Wed, 23 Dec 2026 13:32:25 GMT
Content-Type: text/plain
Content-Length: 3
Connection: keep-alive

ok
```

```sh
curl --cacert tls-proxy/certs/tls.crt -i https://localhost:8443/

HTTP/1.1 200 OK
Server: nginx/1.31.11
Date: Wed, 23 Dec 2026 13:34:24 GMT
Content-Type: text/html
Content-Length: 147
Connection: keep-alive
Last-Modified: Tue, 22 Dec 2026 17:15:02 GMT
ETag: "6b2ab016-93"
X-Build-SHA: 71e7a3881addc867b7d4727f30091239ba85ac72
Accept-Ranges: bytes

<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <title>My App</title>
</head>
<body>
  <h1>Hello from NGINX</h1>
</body>
</html>
```

```sh
curl -i https://localhost:8443/

curl: (60) SSL certificate OpenSSL verify result: self-signed certificate (18)
More details here: https://curl.se/docs/sslcerts.html

curl failed to verify the legitimacy of the server and therefore could not
establish a secure connection to it. To learn more about this situation and
how to fix it, please visit the webpage mentioned above.
```

### Limitations

- The certificate is self-signed, so clients need `--cacert` or `-k`. Production would use a CA and automatic renewal.
- The key is passed as a job variable, so it is visible in the job spec and plan output. Production would use Vault or Nomad variables with ACLs.
- Traffic between the proxy and the application is plain HTTP.