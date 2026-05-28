# AWS Resource Tracker 🛰️

A DevOps shell script that connects to your AWS account and generates a full audit report of your cloud resources — with built-in security checks.

Built as a portfolio project to demonstrate cloud infrastructure awareness, Bash scripting, and AWS CLI proficiency.

---

## 📸 Sample Output

```
  AWS Resource Tracker v2.0.0
────────────────────────────────────────────────────────────
[OK]    AWS CLI found: aws-cli/2.34.55
[OK]    Authenticated as: arn:aws:iam::123456789012:user/thomson-admin
[INFO]  Account ID : 123456789012
[INFO]  Region     : us-east-1
[INFO]  Service    : all

────────────────────────────────────────────────────────────
  🖥️  EC2 — Elastic Compute Cloud
────────────────────────────────────────────────────────────

  What is this?
  EC2 is AWS's virtual machine service — think of it as renting a computer
  in the cloud. You are billed as long as an instance is RUNNING.

[INFO]  Total EC2 instances: 3
  ● Running : 2   ● Stopped : 1

────────────────────────────────────────────────────────────
  📊  Summary
────────────────────────────────────────────────────────────
  🖥️  EC2 Instances               3
  🪣  S3 Buckets                  4
  ⚡  Lambda Functions            2
  🔐  IAM Users                  2
  🌐  VPCs                       1
  🛡️  Security Groups             3
```

---

## 🚀 Features

- **6 AWS services tracked** — EC2, S3, Lambda, IAM, VPC, Security Groups
- **Security auditing** — flags public S3 buckets, IAM users without MFA, and Security Groups open to the internet
- **Plain-English explanations** — each section explains what the service is before showing live data
- **Flexible filtering** — scan everything or target one service
- **Multi-region support** — pass any AWS region via flag
- **Export to file** — save full report to a timestamped `.txt` file
- **Color-coded output** — clean, readable terminal formatting

---

## 🛠️ Prerequisites

- [AWS CLI v2](https://docs.aws.amazon.com/cli/latest/userguide/install-cliv2.html) installed
- AWS credentials configured (`aws configure`)
- IAM user with these permissions:
  - `ec2:Describe*`
  - `s3:ListBuckets`
  - `s3api:GetPublicAccessBlock`
  - `lambda:ListFunctions`
  - `iam:ListUsers`
  - `iam:ListMFADevices`

---

## ⚙️ Setup

```bash
# Clone the repo
git clone https://github.com/Thomson-dev/aws-resource-tracker.git
cd aws-resource-tracker

# Make the script executable
chmod +x aws_tracker.sh
```

---

## 📖 Usage

```bash
# Track all resources (default region: us-east-1)
./aws_tracker.sh

# Track all resources in a specific region
./aws_tracker.sh --region us-west-2

# Track only EC2 instances
./aws_tracker.sh --service ec2

# Track only S3 buckets
./aws_tracker.sh --service s3

# Track all and export report to a .txt file
./aws_tracker.sh --export

# Full example
./aws_tracker.sh --service lambda --region eu-west-1 --export
```

---

## 🚩 Flags

| Flag | Short | Description | Default |
|---|---|---|---|
| `--region` | `-r` | AWS region to query | `us-east-1` |
| `--service` | `-s` | Service: `ec2` `s3` `lambda` `iam` `vpc` `sg` `all` | `all` |
| `--export` | `-e` | Save report to `.txt` file | off |
| `--verbose` | `-v` | Show raw AWS CLI output | off |
| `--help` | `-h` | Show usage info | — |

---

## 🔍 Services Tracked

| Service | What it tracks | Security Check |
|---|---|---|
| **EC2** | All virtual machines — running vs stopped | — |
| **S3** | All storage buckets | ⚠️ Flags public buckets |
| **Lambda** | All serverless functions + runtime info | — |
| **IAM** | All users on the account | ⚠️ Flags users without MFA |
| **VPC** | Virtual networks and subnets | — |
| **Security Groups** | Firewall rules per instance | ⚠️ Flags open `0.0.0.0/0` ingress |

---

## 🔐 Security Checks Explained

**S3 — Public Bucket Detection**
Checks if `BlockPublicAcls` is disabled on any bucket. A public bucket means anyone on the internet can read your files — a common and dangerous misconfiguration.

**IAM — MFA Check**
Lists every IAM user with zero MFA devices attached. Without MFA, a stolen password gives an attacker full access to your AWS account.

**Security Groups — Open Ingress**
Flags any security group that allows traffic from `0.0.0.0/0` (the entire internet). SSH port 22 open to the world is one of the most exploited cloud misconfigurations.

---

## 📁 Project Structure

```
aws-resource-tracker/
├── aws_tracker.sh       # Main tracker script
├── README.md            # This file
└── aws_report_*.txt     # Generated reports (gitignored)
```

---

## 🔧 Extending the Tracker

Each service follows the same pattern — easy to add new ones:

```bash
track_rds() {
  section_header "🗄️  RDS — Relational Database Service"

  explain "RDS is AWS's managed database service. Instead of installing and
  managing a database server yourself, AWS handles backups, updates, and
  availability automatically."

  local count
  count=$(aws rds describe-db-instances \
    --region "$REGION" \
    --query "length(DBInstances)" \
    --output text 2>/dev/null)

  log_info "Total RDS instances: ${count}"
}
```

Then add `rds)  track_rds ;;` to the `case` block in `main()`.

---

## 🗺️ Roadmap

- [ ] RDS and ElastiCache tracking
- [ ] Cost estimation via AWS Cost Explorer API
- [ ] HTML report output
- [ ] SNS email alert when security risks are found
- [ ] Support for multiple regions in one run

---

## 🧰 Tech Stack

- **Shell** — Bash (`set -euo pipefail` for safety)
- **Cloud** — AWS CLI v2
- **Services** — EC2, S3, Lambda, IAM, VPC, Security Groups

---

## 👨🏾‍💻 Author

**Thomson** — Computer Science student, University of Lagos  
[GitHub](https://github.com/Thomson-dev) · Lagos, Nigeria 🇳🇬

---

> ⚠️ Always use an IAM user with least-privilege permissions. Never run cloud scripts as root.
