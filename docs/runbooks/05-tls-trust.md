# Runbook 05: Verified TLS to the Proxmox API

The API is consumed with full certificate validation; `insecure` modes are not used ([ADR-0003](../decisions/0003-verified-tls.md)).

| File on pve | Content |
|---|---|
| `/etc/pve/pve-root-ca.pem` | cluster CA, 10-year validity |
| `/etc/pve/priv/pve-root-ca.key` | CA private key (never leaves the node) |
| `/etc/pve/local/pve-ssl.pem` | node certificate, 2-year validity, served by `pveproxy` on 8006 |

## 1. Node certificate

```bash
sudo openssl x509 -in /etc/pve/local/pve-ssl.pem -noout -subject -issuer -dates -ext subjectAltName
```

Required: `CN=pve.salvo.internal`; SAN contains `DNS:pve.salvo.internal`, `DNS:pve`, `IP Address:192.168.123.10`;
issuer `PVE Cluster Manager CA`.

Reissue after correcting the `search` domain ([runbook 01](01-proxmox-host.md)):

```bash
sudo pvecm updatecerts --force
sudo systemctl restart pveproxy
```

`notBefore` is backdated by about 24 h to tolerate client clock skew; use the timestamp change, not the date, to confirm reissue.

## 2. CA trust on ops01

Reference fingerprint, read on pve:

```bash
sudo openssl x509 -in /etc/pve/pve-root-ca.pem -noout -fingerprint -sha256
# SHA256 A3:B3:89:E1:98:C4:22:B8:46:9A:68:AD:C9:80:DD:EA:0F:8A:07:D2:3D:0A:67:60:80:30:B5:3F:3E:91:5F:D1
```

On ops01 the PEM is installed as `/usr/local/share/ca-certificates/salvo-pve-root-ca.crt`, its fingerprint compared with the
reference, then:

```bash
sudo update-ca-certificates
```

## Verification

```bash
curl -sS -o /dev/null -w "%{http_code}\n" https://192.168.123.10:8006/api2/json/version
curl -sS -o /dev/null -w "%{http_code}\n" --resolve pve.salvo.internal:8006:192.168.123.10 https://pve.salvo.internal:8006/api2/json/version
curl -sS -o /dev/null -w "%{http_code}\n" --resolve evil.salvo.internal:8006:192.168.123.10 https://evil.salvo.internal:8006/api2/json/version
```

| Case | Result |
|---|---|
| IP SAN | `401` (handshake verified, unauthenticated request) |
| DNS SAN | `401` |
| Name not in SAN | `curl: (60) no alternative certificate subject name matches`, `000` |

Superseded in stage 5 by a certificate from the Salvo PKI (R-05).
