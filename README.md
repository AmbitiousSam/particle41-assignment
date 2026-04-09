# SimpleTimeService

A lightweight microservice that returns the current timestamp and visitor's IP address, deployed to AWS ECS Fargate using Terraform.

Built for the [Particle41 Senior DevOps Challenge](https://github.com/Particle41/devops-challenge-senior).

## Architecture

```
                    Internet
                       │
                       ▼
              ┌────────────────┐
              │  Application   │
              │ Load Balancer  │  ← Public Subnets (2 AZs)
              └───────┬────────┘
                      │
         ┌────────────┼────────────┐
         ▼                         ▼
   ┌───────────┐            ┌───────────┐
   │ ECS Task  │            │ ECS Task  │  ← Private Subnets (2 AZs)
   │  Fargate  │            │  Fargate  │
   └───────────┘            └───────────┘
         │                         │
         └────────────┬────────────┘
                      ▼
              ┌───────────────┐
              │  NAT Gateway  │  ← Public Subnet (outbound only)
              └───────────────┘
```

**Key design decisions:**
- **ECS Fargate** — serverless containers, no EC2 instances to manage
- **Private subnets** for compute — tasks are not directly accessible from the internet
- **ALB** in public subnets — single entry point with health checks
- **Single NAT Gateway** — cost-effective for this deployment (production would use one per AZ)
- **Auto-scaling** on CPU/memory (70% target) with 1–4 task range

## API Response

```json
{
  "timestamp": "2026-04-08T15:30:00Z",
  "ip": "203.0.113.50"
}
```

| Endpoint | Description |
|----------|-------------|
| `GET /` | Returns JSON with current UTC timestamp and client IP |
| `GET /health` | Returns `{"status":"ok"}` — used by ALB health checks |

## Prerequisites

| Tool | Version | Installation |
|------|---------|-------------|
| Go | 1.22+ | [golang.org/dl](https://golang.org/dl/) |
| Docker | 20.10+ | [docs.docker.com/get-docker](https://docs.docker.com/get-docker/) |
| Terraform | 1.5+ | [developer.hashicorp.com/terraform/install](https://developer.hashicorp.com/terraform/install) |
| AWS CLI | 2.x | [docs.aws.amazon.com/cli/latest/userguide/install-cliv2.html](https://docs.aws.amazon.com/cli/latest/userguide/install-cliv2.html) |

## AWS Authentication

Configure AWS credentials before deploying:

```bash
# Option 1: AWS CLI (recommended)
aws configure
# Enter your AWS Access Key ID, Secret Access Key, region (us-east-1), and output format

# Option 2: Environment variables
export AWS_ACCESS_KEY_ID="your-access-key"
export AWS_SECRET_ACCESS_KEY="your-secret-key"
export AWS_REGION="us-east-1"

# Option 3: AWS SSO
aws sso login --profile your-profile
export AWS_PROFILE=your-profile
```

The IAM user/role needs permissions for: VPC, EC2, ECS, ELB, IAM, CloudWatch, Auto Scaling.

## Quick Start

### 1. Run Locally

```bash
cd app
go run main.go
# In another terminal:
curl http://localhost:8080
```

### 2. Run with Docker

```bash
docker build -t simpletimeservice ./app
docker run -p 8080:8080 simpletimeservice
curl http://localhost:8080
```

### 3. Deploy to AWS

```bash
cd terraform

# Review and update terraform.tfvars if needed (especially container_image)
terraform init
terraform plan
terraform apply
```

After deployment completes (~3-5 minutes):

```bash
# Get the service URL
curl $(terraform output -raw alb_url)
```

## Configuration

All Terraform variables have sensible defaults. Override in `terraform.tfvars`:

| Variable | Default | Description |
|----------|---------|-------------|
| `aws_region` | `us-east-1` | AWS region |
| `project_name` | `simpletimeservice` | Resource naming prefix |
| `container_image` | `ghcr.io/ambitioussam/particle41-assignment:latest` | Docker image URI |
| `task_cpu` | `256` | Fargate CPU (256 = 0.25 vCPU) |
| `task_memory` | `512` | Fargate memory in MB |
| `desired_count` | `2` | Number of running tasks |
| `min_capacity` | `1` | Auto-scaling minimum |
| `max_capacity` | `4` | Auto-scaling maximum |

See [`terraform/variables.tf`](terraform/variables.tf) for the full list.

## CI/CD Pipeline

GitHub Actions workflow (`.github/workflows/ci-cd.yml`) runs on push/PR to `main`:

1. **Build & Push** — runs Go tests, builds Docker image, pushes to ghcr.io
2. **Terraform** (main branch only) — init, validate, plan, apply

### Required GitHub Secrets

For the Terraform job, add these secrets in your repository settings:

| Secret | Description |
|--------|-------------|
| `AWS_ACCESS_KEY_ID` | AWS access key |
| `AWS_SECRET_ACCESS_KEY` | AWS secret key |

The `GITHUB_TOKEN` for ghcr.io is provided automatically.

## Remote Backend (Optional)

To enable S3 + DynamoDB state locking:

1. Create the S3 bucket and DynamoDB table:
```bash
aws s3api create-bucket --bucket simpletimeservice-tfstate --region us-east-1
aws s3api put-bucket-versioning --bucket simpletimeservice-tfstate --versioning-configuration Status=Enabled
aws dynamodb create-table \
  --table-name terraform-locks \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST
```

2. Uncomment the backend block in `terraform/backend.tf`

3. Re-initialize: `terraform init -migrate-state`

## Production Improvements

- **HTTPS/TLS** — ACM certificate + Route53 DNS + HTTPS listener on ALB
- **Multi-AZ NAT** — one NAT Gateway per AZ for high availability
- **WAF** — AWS WAF on the ALB for DDoS/bot protection
- **Secrets Management** — AWS Secrets Manager for sensitive config
- **Container-level health check** — custom Go binary for ECS health checks (distroless has no shell)
- **Access logging** — ALB access logs to S3

## Cleanup

Remove all AWS resources to stop incurring charges:

```bash
cd terraform
terraform destroy
```

## Project Structure

```
.
├── .github/workflows/ci-cd.yml   # CI/CD pipeline
├── app/
│   ├── main.go                   # Go HTTP server
│   ├── main_test.go              # Unit tests
│   ├── go.mod                    # Go module
│   └── Dockerfile                # Multi-stage build (distroless)
├── terraform/
│   ├── providers.tf              # AWS provider config
│   ├── variables.tf              # Input variables
│   ├── terraform.tfvars          # Variable values
│   ├── main.tf                   # Data sources and locals
│   ├── vpc.tf                    # VPC, subnets, NAT, routes
│   ├── security_groups.tf        # ALB and ECS security groups
│   ├── iam.tf                    # ECS execution and task roles
│   ├── cloudwatch.tf             # Log group
│   ├── alb.tf                    # Load balancer, target group, listener
│   ├── ecs.tf                    # Cluster, task definition, service
│   ├── autoscaling.tf            # CPU/memory auto-scaling policies
│   ├── outputs.tf                # ALB URL and resource names
│   └── backend.tf                # Remote state (commented out)
├── .gitignore
├── .dockerignore
└── README.md
```
