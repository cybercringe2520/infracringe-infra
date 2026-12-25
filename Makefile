SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c

AWS_PROFILE ?= infracringe
export AWS_PROFILE

PROJECT    := infracringe
ACCOUNT_ID := 621422877430
REGION     := eu-north-1
CLUSTER    := $(PROJECT)
PLATFORM   := platform

.PHONY: help setup lint check-aws check-ip up down status

help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "}; {printf "  %-10s %s\n", $$1, $$2}'

setup: ## Install Git hooks
	pre-commit install

lint: ## Run all checks on all files
	pre-commit run --all-files

check-aws: ## Check the AWS login is the project role, not root
	@arn=$$(aws sts get-caller-identity --query Arn --output text 2>/dev/null) || { echo "Not logged in. Run: aws login --profile $(AWS_PROFILE)"; exit 1; }; \
	case "$$arn" in \
	  "arn:aws:sts::$(ACCOUNT_ID):assumed-role/AccountFullAccessRole/"*) echo "AWS OK: $$arn" ;; \
	  *) echo "Wrong AWS identity: $$arn"; echo "Expected AccountFullAccessRole in $(ACCOUNT_ID). Run: aws login --profile $(AWS_PROFILE)"; exit 1 ;; \
	esac

check-ip: ## Check your public IP matches admin_cidr for the EKS API
	@ip=$$(curl -fsS https://checkip.amazonaws.com); \
	if grep -q "\"$$ip/32\"" $(PLATFORM)/terraform.tfvars; then echo "IP OK: $$ip"; \
	else echo "Your IP is $$ip, but $(PLATFORM)/terraform.tfvars has:"; grep admin_cidr $(PLATFORM)/terraform.tfvars; exit 1; fi

up: check-aws check-ip ## Create VPC, EKS and nodes, then connect kubectl
	terraform -chdir=$(PLATFORM) init -input=false
	terraform -chdir=$(PLATFORM) apply
	aws eks update-kubeconfig --name $(CLUSTER) --region $(REGION) --profile $(AWS_PROFILE) --alias $(CLUSTER)
	kubectl wait --for=condition=Ready nodes --all --timeout=300s
	kubectl get nodes -L kubernetes.io/arch,node.kubernetes.io/instance-type,eks.amazonaws.com/capacityType

down: check-aws ## Destroy everything in platform/ (VPC, EKS, nodes)
	terraform -chdir=$(PLATFORM) init -input=false
	terraform -chdir=$(PLATFORM) destroy
	@$(MAKE) --no-print-directory status

status: check-aws ## Show paid platform resources running in AWS now
	@c=$$(aws eks list-clusters --query 'clusters' --output text); echo "EKS clusters: $${c:-none}"
	@i=$$(aws ec2 describe-instances --filters Name=tag:eks:cluster-name,Values=$(CLUSTER) Name=instance-state-name,Values=pending,running --query 'Reservations[].Instances[].InstanceId' --output text); echo "EKS nodes:    $${i:-none}"
	@n=$$(aws ec2 describe-nat-gateways --filter Name=tag:Project,Values=$(PROJECT) Name=state,Values=pending,available --query 'NatGateways[].NatGatewayId' --output text); echo "NAT gateways: $${n:-none}"
	@e=$$(aws ec2 describe-addresses --filters Name=tag:Project,Values=$(PROJECT) --query 'Addresses[].PublicIp' --output text); echo "Elastic IPs:  $${e:-none}"
	@v=$$(aws ec2 describe-vpcs --filters Name=tag:Project,Values=$(PROJECT) --query 'Vpcs[].VpcId' --output text); echo "VPCs:         $${v:-none}"
	@r=$$(aws rds describe-db-instances --query "DBInstances[?TagList[?Key=='Project' && Value=='$(PROJECT)']].[DBInstanceIdentifier,DBInstanceStatus]" --output text); echo "RDS:          $${r:-none}"
