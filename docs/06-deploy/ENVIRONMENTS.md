# Environments

> **TL;DR** <!-- fill: environments | hosting | how config and secrets are supplied | who can deploy where -->
> No secrets in the repo. Names of variables live in `.env.example`; values live in the secret store.

## 1. Environment matrix
| Env | Purpose | Host / URL | Data | Deploy trigger | Approver |
|---|---|---|---|---|---|
| local | dev | | synthetic | manual | dev |
| dev/stage | integration, UAT | | synthetic or masked | merge to main | lead |
| prod | live | | real | tagged release | client + lead |

## 2. Configuration
| Variable | Purpose | Required | Where set |
|---|---|---|---|

## 3. Secrets
Store, rotation, access. <!-- fill -->

## 4. Network and access
Ports, firewall, VPN, TLS, DNS. <!-- fill -->

## 5. Database and migrations
Provisioning, migration command, backup and restore. <!-- fill -->
