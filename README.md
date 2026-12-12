# Multi-Stack Voting App: DevOps Infrastructure Automation

A polyglot microservices voting app (**Cats vs Dogs**), containerized with Docker, provisioned on AWS with Terraform, and configured and deployed with Ansible.

> Ironhack DevOps Bootcamp, Project 1. Forked from [Pokfinner/ironhack-project-1](https://github.com/Pokfinner/ironhack-project-1), based on [Docker Samples' example-voting-app](https://github.com/dockersamples/example-voting-app).

---

## Architecture

```
                         Internet
                            │
             ┌──────────────┴──────────────┐
             │  Application Load Balancer  │   public subnets
             │  (eu-central-1a + 1b)       │   10.20.1.0/24, 10.20.2.0/24
             └──────┬───────────────┬──────┘
             /vote* │               │ /result*
      ┌─────────────▼───┐     ┌─────▼───────────┐
      │ gm-vote         │     │ gm-result       │   private app subnet
      │ Python / Flask  │     │ Node.js         │   10.20.31.0/24
      └────────┬────────┘     └────────┬────────┘
               │ :6379                 │ :5432
      ┌────────▼────────────────┐      │
      │ gm-backend              │      │           private backend subnet
      │ Redis + Worker (.NET)   │      │           10.20.11.0/24
      └────────┬────────────────┘      │
               │ :5432                 │
      ┌────────▼───────────────────────▼┐
      │ gm-db: PostgreSQL (+ volume)    │          private db subnet
      └─────────────────────────────────┘          10.20.21.0/24

  gm-bastion (public subnet): the only SSH entry point, reachable from my IP only
  NAT gateway: outbound internet for the private instances (Docker image pulls)
```

### Services

| Service | Stack | Role |
|---|---|---|
| **vote** | Python 3.15 · Flask · Gunicorn | Web page where users vote; pushes votes to Redis |
| **redis** | Redis (official image) | In-memory queue for incoming votes |
| **worker** | C# · .NET 10 | Moves votes from Redis into PostgreSQL |
| **db** | PostgreSQL 18 (official image) | Persistent vote storage |
| **result** | Node.js 26 · Express · Socket.IO | Live results page, reads from PostgreSQL |

### Connections and configuration

| Container | Instance | Connects to | Environment variables |
|---|---|---|---|
| vote | gm-vote | Redis on gm-backend (remote, by IP) | `REDIS_HOST` |
| result | gm-result | Postgres on gm-db (remote, by IP) | `PG_HOST`, `PG_PASSWORD` |
| worker | gm-backend | Redis (local, by container name on a Docker network) and Postgres on gm-db (remote, by IP) | `REDIS_HOST`, `DB_HOST`, `DB_PASSWORD` |
| db | gm-db | none | `POSTGRES_PASSWORD` |

---

## Tech stack

- **Docker / Buildx**: multi-architecture images (`linux/amd64` + `linux/arm64`) published to Docker Hub
- **Docker Compose**: local run of the whole stack
- **Terraform**: all AWS infrastructure, remote state in S3 with DynamoDB locking
- **Ansible**: Docker installation, CloudWatch Agent, container deployment; secrets in **Ansible Vault**
- **AWS**: VPC, EC2, NAT Gateway, ALB, IAM, CloudWatch (Logs, Metrics, Alarms), SNS

### Docker Hub images

- `guimaber26/gm-vote:latest`
- `guimaber26/gm-result:latest`
- `guimaber26/gm-worker:latest`

---

## Repository structure

```
.
├── vote/ result/ worker/        # Application source code and Dockerfiles
├── healthchecks/                # Health check scripts for Redis and Postgres (Compose)
├── docker-compose.yml           # Local run using my published images
├── terraform/
│   ├── backend/                 # S3 bucket + DynamoDB table for remote state (local state)
│   └── infra/                   # All application infrastructure (remote state in S3)
│       ├── main.tf              # Provider and S3 backend
│       ├── network.tf           # VPC, subnets, internet gateway, route tables
│       ├── nat.tf               # NAT gateway and private route
│       ├── security.tf          # Security groups (bastion, ALB, frontend, backend, db)
│       ├── key.tf               # SSH key pair
│       ├── ec2.tf               # Bastion, vote, result, backend and db instances
│       ├── alb.tf               # Load balancer, target groups, path-based rules
│       ├── iam.tf               # Instance role for CloudWatch
│       ├── monitoring.tf        # Log group, SNS email alerts, CloudWatch alarms
│       ├── variables.tf
│       └── outputs.tf
└── ansible/
    ├── ansible.cfg
    ├── inventory.ini            # Uses host aliases from ~/.ssh/config
    ├── group_vars/all/
    │   ├── vars.yml             # Private IPs and Docker Hub user
    │   └── vault.yml            # Encrypted DB password (Ansible Vault)
    ├── install-docker.yml
    ├── install-cloudwatch-agent.yml
    └── deploy-app.yml
```

---

## How to run it

### 1. Locally with Docker Compose

```bash
echo 'DB_PASSWORD=choose-a-password' > .env
docker compose up -d
```

- Vote: http://localhost:8080/vote
- Result: http://localhost:8081/result/

### 2. On AWS

**Prerequisites:** AWS CLI configured (region `eu-central-1`), Terraform ≥ 1.10, Ansible ≥ 2.15, an SSH key at `~/.ssh/gm-voting-key`.

**a) Remote state backend** (once):

```bash
cd terraform/backend
terraform init
terraform apply
```

**b) Infrastructure:** create `terraform/infra/terraform.tfvars` (it's git-ignored):

```hcl
my_ip_cidr  = "<your-public-ip>/32"
alert_email = "<your-email>"
```

```bash
cd terraform/infra
terraform init
terraform apply
```

Confirm the SNS subscription email that AWS sends you.

**c) SSH access through the bastion:** add to `~/.ssh/config`, using the IPs from `terraform output`:

```
Host gm-bastion
  HostName <bastion_public_ip>
  User ubuntu
  IdentityFile ~/.ssh/gm-voting-key

Host gm-vote
  HostName <vote_private_ip>
  User ubuntu
  IdentityFile ~/.ssh/gm-voting-key
  ProxyJump gm-bastion
```

Repeat the second block for `gm-result`, `gm-backend` and `gm-db`, with their private IPs.

**d) Configuration and deployment:** update `ansible/group_vars/all/vars.yml` with the backend and db private IPs. Create your own `vault.yml` with `db_password`, encrypted with `ansible-vault encrypt`. Then:

```bash
cd ansible
ansible-playbook install-docker.yml --ask-vault-pass
ansible-playbook install-cloudwatch-agent.yml --ask-vault-pass
ansible-playbook deploy-app.yml --ask-vault-pass
```

**e) Open the app** at `http://<alb_dns_name>/vote` and `http://<alb_dns_name>/result`

**f) Clean up** (the NAT gateway, ALB and instances are billed hourly):

```bash
cd terraform/infra
terraform destroy
```

---

## Security

- All application instances are in **private subnets**; only the ALB and the bastion are public.
- **SSH** is allowed only from my IP to the bastion, and only from the bastion to the other instances.
- Security groups reference **other security groups**, not IP ranges: Redis accepts traffic only from the vote/result group, and Postgres only from the worker and result groups.
- Secrets are never committed: `.env`, `terraform.tfvars` and state files are git-ignored, and the DB password is encrypted with **Ansible Vault**.
- Containers run as **non-root users**.
- The Terraform state is **encrypted** in S3, with versioning and public access blocked.

## Monitoring

- **Logs:** every container sends its output to CloudWatch Logs (`/gm-voting-app/containers`) through Docker's `awslogs` driver, with one stream per service.
- **Metrics:** CPU (EC2 default), plus memory and disk from the **CloudWatch Agent**.
- **Alarms** (email via SNS): CPU > 70%, memory > 80%, and **unhealthy ALB targets**, which means a container is down.

---

## Add-ons completed

- [x] Proper security group configuration
- [x] Persistent volume for PostgreSQL
- [x] S3 bucket and DynamoDB table provisioned with Terraform
- [x] Individual bastion host
- [x] Application Load Balancer with path-based routing across 2 availability zones
- [x] Logging and monitoring with CloudWatch and email alarms
- [x] Running the apps locally without Docker

---

## Lessons learned

- **Multi-architecture images:** images built on an Apple Silicon Mac (arm64) don't run on amd64 EC2 instances. Docker Buildx builds both under one tag.
- **Local vs remote connections:** containers on the same Docker network reach each other by **name**; across instances they need **private IPs**.
- **The same setting, different names:** the database host is `PG_HOST` in result but `DB_HOST` in worker. Read every Dockerfile.
- **Security group descriptions can't be edited in AWS:** changing one forces Terraform to replace the whole group. Always check `terraform plan` for `destroy` before applying.
- **Monitoring caught a real bug:** the result health check returned **301** on `/result` (Express redirects to `/result/`). The site seemed to work because an ALB sends traffic to unhealthy targets when all of them are unhealthy. Fixed by checking `/result/`.
- **DynamoDB locking is deprecated** in recent Terraform versions in favor of native S3 locking (`use_lockfile`). I kept DynamoDB because the brief required it.
- **Dynamic public IPs:** my home IP changed between sessions and blocked SSH. Keeping it in a variable made the fix a one-line change.

---

## Author

**Guido Martini**: [GitHub @maberguido](https://github.com/maberguido)
