#!/bin/bash

# =============================================================================
#  AWS Resource Tracker
#  Author : Thomson
#  Version: 2.0.0
#  Description: Tracks and reports on key AWS resources in your account.
#               Supports EC2, S3, Lambda, IAM, VPC, and Security Groups.
#               Each service section includes a plain-English explanation
#               of what the service is before showing live data.
# =============================================================================

set -euo pipefail

# ─────────────────────────────────────────────
#  COLORS & FORMATTING
# ─────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
RESET='\033[0m'

# ─────────────────────────────────────────────
#  DEFAULTS
# ─────────────────────────────────────────────
REGION="${AWS_DEFAULT_REGION:-us-east-1}"
SERVICE="all"
EXPORT=false
OUTPUT_FILE="aws_report_$(date +%Y%m%d_%H%M%S).txt"
VERBOSE=false

# ─────────────────────────────────────────────
#  HELPERS
# ─────────────────────────────────────────────
log_info()    { echo -e "${CYAN}[INFO]${RESET}  $1"; }
log_success() { echo -e "${GREEN}[OK]${RESET}    $1"; }
log_warn()    { echo -e "${YELLOW}[WARN]${RESET}  $1"; }
log_error()   { echo -e "${RED}[ERROR]${RESET} $1" >&2; }

divider() {
  echo -e "${DIM}────────────────────────────────────────────────────────────${RESET}"
}

section_header() {
  echo ""
  divider
  echo -e "  ${BOLD}${BLUE}$1${RESET}"
  divider
}

explain() {
  echo ""
  echo -e "  ${BOLD}What is this?${RESET}"
  echo -e "  ${DIM}$1${RESET}"
  echo ""
}

usage() {
  cat <<EOF

${BOLD}Usage:${RESET}
  ./aws_tracker.sh [OPTIONS]

${BOLD}Options:${RESET}
  -r, --region    <region>    AWS region to query         (default: us-east-1)
  -s, --service   <service>   Service to track: ec2 | s3 | lambda | iam | vpc | sg | all
                                                          (default: all)
  -e, --export                Export report to a .txt file
  -v, --verbose               Show raw AWS CLI output
  -h, --help                  Show this help message

${BOLD}Examples:${RESET}
  ./aws_tracker.sh
  ./aws_tracker.sh --region us-west-2
  ./aws_tracker.sh --service ec2 --region eu-west-1
  ./aws_tracker.sh --service all --export

EOF
  exit 0
}

# ─────────────────────────────────────────────
#  PARSE ARGUMENTS
# ─────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
  case "$1" in
    -r|--region)   REGION="$2";  shift 2 ;;
    -s|--service)  SERVICE="$2"; shift 2 ;;
    -e|--export)   EXPORT=true;  shift   ;;
    -v|--verbose)  VERBOSE=true; shift   ;;
    -h|--help)     usage ;;
    *) log_error "Unknown option: $1"; usage ;;
  esac
done

# ─────────────────────────────────────────────
#  PREFLIGHT CHECKS
# ─────────────────────────────────────────────
preflight_checks() {
  echo ""
  echo -e "${BOLD}  AWS Resource Tracker v2.0.0${RESET}"
  divider

  # Check AWS CLI installed
  if ! command -v aws &>/dev/null; then
    log_error "AWS CLI is not installed. Install it from https://aws.amazon.com/cli/"
    exit 1
  fi
  log_success "AWS CLI found: $(aws --version 2>&1 | head -1)"

  # Check AWS credentials configured
  if ! aws sts get-caller-identity --region "$REGION" &>/dev/null; then
    log_error "AWS credentials not configured or invalid. Run: aws configure"
    exit 1
  fi

  ACCOUNT_ID=$(aws sts get-caller-identity --query "Account" --output text 2>/dev/null)
  CALLER_ARN=$(aws sts get-caller-identity --query "Arn"     --output text 2>/dev/null)

  log_success "Authenticated as: ${CALLER_ARN}"
  log_info    "Account ID : ${ACCOUNT_ID}"
  log_info    "Region     : ${REGION}"
  log_info    "Service    : ${SERVICE}"
  echo ""
}

# ─────────────────────────────────────────────
#  TRACKER FUNCTIONS
# ─────────────────────────────────────────────

track_ec2() {
  section_header "🖥️  EC2 — Elastic Compute Cloud"

  explain "EC2 is AWS's virtual machine service — think of it as renting a computer in the cloud.
  When you deploy a backend app, it runs on an EC2 instance. Each instance has a CPU,
  RAM, storage, and an IP address. You are billed as long as an instance is RUNNING,
  even if no traffic is hitting it — so stopped instances save you money."

  local instances
  instances=$(aws ec2 describe-instances \
    --region "$REGION" \
    --query "Reservations[*].Instances[*].{ID:InstanceId,Type:InstanceType,State:State.Name,AZ:Placement.AvailabilityZone,PublicIP:PublicIpAddress,Name:Tags[?Key=='Name']|[0].Value}" \
    --output table 2>/dev/null)

  local count
  count=$(aws ec2 describe-instances \
    --region "$REGION" \
    --query "length(Reservations[*].Instances[*])" \
    --output text 2>/dev/null)

  if [[ "$count" -eq 0 ]]; then
    log_warn "No EC2 instances found in ${REGION}."
  else
    log_info "Total EC2 instances: ${BOLD}${count}${RESET}"
    echo ""
    echo "$instances"

    # Running vs stopped breakdown
    local running stopped
    running=$(aws ec2 describe-instances \
      --region "$REGION" \
      --filters "Name=instance-state-name,Values=running" \
      --query "length(Reservations[*].Instances[*])" \
      --output text 2>/dev/null)
    stopped=$(aws ec2 describe-instances \
      --region "$REGION" \
      --filters "Name=instance-state-name,Values=stopped" \
      --query "length(Reservations[*].Instances[*])" \
      --output text 2>/dev/null)

    echo ""
    echo -e "  ${GREEN}● Running : ${running}${RESET}   ${RED}● Stopped : ${stopped}${RESET}"
  fi
}

track_s3() {
  section_header "🪣  S3 — Simple Storage Service"

  explain "S3 is AWS's file storage service — think of it as Google Drive for your application.
  You use S3 to store images, videos, backups, logs, and static websites. Files are stored
  in containers called 'buckets'. A PUBLIC bucket means anyone on the internet can read
  your files — this is one of the most common cloud misconfigurations and a serious
  security risk if the bucket contains sensitive data."

  local buckets
  buckets=$(aws s3api list-buckets \
    --query "Buckets[*].{Name:Name,Created:CreationDate}" \
    --output table 2>/dev/null)

  local count
  count=$(aws s3api list-buckets \
    --query "length(Buckets)" \
    --output text 2>/dev/null)

  if [[ "$count" -eq 0 ]]; then
    log_warn "No S3 buckets found."
  else
    log_info "Total S3 buckets: ${BOLD}${count}${RESET}"
    echo ""
    echo "$buckets"

    # Check public buckets (best-effort)
    echo ""
    log_info "Checking public access settings per bucket..."
    local public_count=0
    while IFS= read -r bucket_name; do
      local block
      block=$(aws s3api get-public-access-block \
        --bucket "$bucket_name" \
        --query "PublicAccessBlockConfiguration.BlockPublicAcls" \
        --output text 2>/dev/null || echo "ERROR")
      if [[ "$block" == "False" || "$block" == "ERROR" ]]; then
        log_warn "  ⚠️  Potentially public bucket: ${bucket_name}"
        ((public_count++)) || true
      fi
    done < <(aws s3api list-buckets --query "Buckets[*].Name" --output text 2>/dev/null | tr '\t' '\n')

    if [[ "$public_count" -eq 0 ]]; then
      log_success "All buckets have public access blocked."
    fi
  fi
}

track_lambda() {
  section_header "⚡  Lambda — Serverless Functions"

  explain "Lambda lets you run code WITHOUT managing a server. Instead of an EC2 instance
  running 24/7, a Lambda function only runs when triggered — e.g. 'when a file is
  uploaded to S3, resize it'. You pay only for the milliseconds it runs. This makes
  Lambda great for event-driven tasks like sending emails, processing uploads, or
  running scheduled jobs."

  local functions
  functions=$(aws lambda list-functions \
    --region "$REGION" \
    --query "Functions[*].{Name:FunctionName,Runtime:Runtime,Memory:MemorySize,Timeout:Timeout,LastModified:LastModified}" \
    --output table 2>/dev/null)

  local count
  count=$(aws lambda list-functions \
    --region "$REGION" \
    --query "length(Functions)" \
    --output text 2>/dev/null)

  if [[ "$count" -eq 0 ]]; then
    log_warn "No Lambda functions found in ${REGION}."
  else
    log_info "Total Lambda functions: ${BOLD}${count}${RESET}"
    echo ""
    echo "$functions"
  fi
}

track_iam() {
  section_header "🔐  IAM — Identity and Access Management"

  explain "IAM is how AWS manages WHO can do WHAT on your account. Every person or service
  that interacts with AWS needs an IAM identity. Think of it like user accounts and
  permissions on your laptop. MFA (Multi-Factor Authentication) adds a second layer
  of security — like a one-time code from your phone. An IAM user without MFA is a
  serious risk: if their password is stolen, an attacker has full access."

  local users
  users=$(aws iam list-users \
    --query "Users[*].{Username:UserName,UserId:UserId,Created:CreateDate,PasswordLastUsed:PasswordLastUsed}" \
    --output table 2>/dev/null)

  local count
  count=$(aws iam list-users \
    --query "length(Users)" \
    --output text 2>/dev/null)

  if [[ "$count" -eq 0 ]]; then
    log_warn "No IAM users found."
  else
    log_info "Total IAM users: ${BOLD}${count}${RESET}"
    echo ""
    echo "$users"

    # Check for users with no MFA
    echo ""
    log_info "Checking MFA status..."
    local no_mfa=0
    while IFS= read -r username; do
      local mfa_devices
      mfa_devices=$(aws iam list-mfa-devices \
        --user-name "$username" \
        --query "length(MFADevices)" \
        --output text 2>/dev/null)
      if [[ "$mfa_devices" -eq 0 ]]; then
        log_warn "  ⚠️  No MFA device: ${username}"
        ((no_mfa++)) || true
      fi
    done < <(aws iam list-users --query "Users[*].UserName" --output text 2>/dev/null | tr '\t' '\n')

    if [[ "$no_mfa" -eq 0 ]]; then
      log_success "All IAM users have MFA enabled."
    fi
  fi
}

track_vpc() {
  section_header "🌐  VPC — Virtual Private Cloud"

  explain "A VPC is your own private, isolated section of the AWS network. When you launch
  EC2 instances, they don't float freely on the public internet — they live inside a VPC
  with its own IP address range. Inside a VPC you create SUBNETS (smaller network
  segments). Public subnets can reach the internet; private subnets cannot — this is
  how you isolate sensitive resources like databases from the outside world."

  local vpcs
  vpcs=$(aws ec2 describe-vpcs \
    --region "$REGION" \
    --query "Vpcs[*].{VpcId:VpcId,CIDR:CidrBlock,Default:IsDefault,State:State,Name:Tags[?Key=='Name']|[0].Value}" \
    --output table 2>/dev/null)

  local count
  count=$(aws ec2 describe-vpcs \
    --region "$REGION" \
    --query "length(Vpcs)" \
    --output text 2>/dev/null)

  if [[ "$count" -eq 0 ]]; then
    log_warn "No VPCs found in ${REGION}."
  else
    log_info "Total VPCs: ${BOLD}${count}${RESET}"
    echo ""
    echo "$vpcs"

    # Count subnets
    local subnet_count
    subnet_count=$(aws ec2 describe-subnets \
      --region "$REGION" \
      --query "length(Subnets)" \
      --output text 2>/dev/null)
    log_info "Total Subnets in region: ${BOLD}${subnet_count}${RESET}"
  fi
}

track_security_groups() {
  section_header "🛡️  Security Groups — Cloud Firewall Rules"

  explain "Security Groups act as a firewall for your EC2 instances — they control what
  network traffic is allowed IN (ingress) and OUT (egress). For example: 'only allow
  HTTPS traffic on port 443 from the internet'. A Security Group with 0.0.0.0/0 ingress
  means ALL traffic from ANYWHERE on the internet is allowed in — this is dangerous
  unless intentional (e.g. a public web server). SSH (port 22) open to 0.0.0.0/0
  is one of the most exploited misconfigurations in cloud infrastructure."

  local sgs
  sgs=$(aws ec2 describe-security-groups \
    --region "$REGION" \
    --query "SecurityGroups[*].{ID:GroupId,Name:GroupName,VPC:VpcId,Description:Description}" \
    --output table 2>/dev/null)

  local count
  count=$(aws ec2 describe-security-groups \
    --region "$REGION" \
    --query "length(SecurityGroups)" \
    --output text 2>/dev/null)

  if [[ "$count" -eq 0 ]]; then
    log_warn "No Security Groups found in ${REGION}."
  else
    log_info "Total Security Groups: ${BOLD}${count}${RESET}"
    echo ""
    echo "$sgs"

    # Warn about open-world ingress (0.0.0.0/0 on sensitive ports)
    echo ""
    log_info "Checking for open ingress rules (0.0.0.0/0)..."
    local open_sgs
    open_sgs=$(aws ec2 describe-security-groups \
      --region "$REGION" \
      --filters "Name=ip-permission.cidr,Values=0.0.0.0/0" \
      --query "SecurityGroups[*].GroupId" \
      --output text 2>/dev/null)

    if [[ -z "$open_sgs" ]]; then
      log_success "No security groups with open 0.0.0.0/0 ingress found."
    else
      for sg in $open_sgs; do
        log_warn "  ⚠️  Open ingress (0.0.0.0/0): ${sg}"
      done
    fi
  fi
}

# ─────────────────────────────────────────────
#  SUMMARY
# ─────────────────────────────────────────────
print_summary() {
  section_header "📊  Summary"

  local ec2_count s3_count lambda_count iam_count vpc_count sg_count

  ec2_count=$(aws ec2 describe-instances \
    --region "$REGION" \
    --query "length(Reservations[*].Instances[*])" \
    --output text 2>/dev/null || echo "N/A")

  s3_count=$(aws s3api list-buckets \
    --query "length(Buckets)" \
    --output text 2>/dev/null || echo "N/A")

  lambda_count=$(aws lambda list-functions \
    --region "$REGION" \
    --query "length(Functions)" \
    --output text 2>/dev/null || echo "N/A")

  iam_count=$(aws iam list-users \
    --query "length(Users)" \
    --output text 2>/dev/null || echo "N/A")

  vpc_count=$(aws ec2 describe-vpcs \
    --region "$REGION" \
    --query "length(Vpcs)" \
    --output text 2>/dev/null || echo "N/A")

  sg_count=$(aws ec2 describe-security-groups \
    --region "$REGION" \
    --query "length(SecurityGroups)" \
    --output text 2>/dev/null || echo "N/A")

  echo ""
  printf "  %-28s %s\n" "Resource"                    "Count"
  divider
  printf "  %-28s %s\n" "🖥️  EC2 Instances"            "$ec2_count"
  printf "  %-28s %s\n" "🪣  S3 Buckets"               "$s3_count"
  printf "  %-28s %s\n" "⚡  Lambda Functions"          "$lambda_count"
  printf "  %-28s %s\n" "🔐  IAM Users"                "$iam_count"
  printf "  %-28s %s\n" "🌐  VPCs"                     "$vpc_count"
  printf "  %-28s %s\n" "🛡️  Security Groups"           "$sg_count"
  divider
  echo ""
  log_info "Report generated at: $(date)"
  echo ""
}

# ─────────────────────────────────────────────
#  MAIN
# ─────────────────────────────────────────────
main() {
  preflight_checks

  # If exporting, tee output to file
  if [[ "$EXPORT" == true ]]; then
    log_info "Exporting report to: ${OUTPUT_FILE}"
    exec > >(tee -a "$OUTPUT_FILE") 2>&1
  fi

  case "$SERVICE" in
    ec2)    track_ec2 ;;
    s3)     track_s3 ;;
    lambda) track_lambda ;;
    iam)    track_iam ;;
    vpc)    track_vpc ;;
    sg)     track_security_groups ;;
    all)
      track_ec2
      track_s3
      track_lambda
      track_iam
      track_vpc
      track_security_groups
      print_summary
      ;;
    *)
      log_error "Unknown service: '${SERVICE}'. Valid options: ec2 | s3 | lambda | iam | vpc | sg | all"
      exit 1
      ;;
  esac

  if [[ "$EXPORT" == true ]]; then
    echo ""
    log_success "Report saved to: ${OUTPUT_FILE}"
  fi
}

main
