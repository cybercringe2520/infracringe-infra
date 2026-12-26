SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c

AWS_PROFILE ?= infracringe
export AWS_PROFILE

PROJECT    := infracringe
DOMAIN := infracringe.dev
ACCOUNT_ID := 621422877430
REGION     := eu-north-1
CLUSTER    := $(PROJECT)
PLATFORM   := platform

GITOPS_RAW   := https://raw.githubusercontent.com/cybercringe2520/infracringe-gitops/main
ARGOCD_CHART := 10.20.14

.PHONY: help setup lint check-aws check-ip up argocd down status unpublish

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

up: check-aws check-ip ## Create VPC, EKS, nodes and RDS, connect kubectl, then install ArgoCD
	terraform -chdir=$(PLATFORM) init -input=false
	terraform -chdir=$(PLATFORM) apply
	aws eks update-kubeconfig --name $(CLUSTER) --region $(REGION) --profile $(AWS_PROFILE) --alias $(CLUSTER)
	kubectl wait --for=condition=Ready nodes --all --timeout=300s
	kubectl get nodes -L kubernetes.io/arch,node.kubernetes.io/instance-type,eks.amazonaws.com/capacityType
	@$(MAKE) --no-print-directory argocd

argocd: check-aws ## Install ArgoCD and the root app; ArgoCD syncs everything else from Git
	helm repo add argo https://argoproj.github.io/argo-helm --force-update
	helm upgrade --install argocd argo/argo-cd --namespace argocd --create-namespace --version $(ARGOCD_CHART) -f $(GITOPS_RAW)/argocd/values.yaml --wait
	kubectl apply -f $(GITOPS_RAW)/argocd/root.yaml
	kubectl wait --for=create application/infracringe -n argocd --timeout=300s
	kubectl wait --for=jsonpath='{.status.sync.status}'=Synced application/infracringe -n argocd --timeout=900s
	kubectl wait --for=jsonpath='{.status.health.status}'=Healthy application/infracringe -n argocd --timeout=300s
	kubectl get applications -n argocd

down: check-aws ## Remove the public API (ALB, DNS record) first, then destroy everything in platform/
	@$(MAKE) --no-print-directory unpublish
	terraform -chdir=$(PLATFORM) init -input=false
	terraform -chdir=$(PLATFORM) destroy
	@$(MAKE) --no-print-directory status
	@l=$$(aws elbv2 describe-load-balancers --query "LoadBalancers[?starts_with(LoadBalancerName, 'k8s-')].LoadBalancerName" --output text); echo "Load balancers: $${l:-none}"

# The ALB, its security groups and the api.<domain> record are created by controllers
# inside the cluster, not by Terraform. Delete the Gateway while the controllers still run,
# or the ALB keeps costing money and its security groups block the VPC deletion.
unpublish: check-aws ## Delete the Gateway so the ALB and the DNS record go away before destroy
	@if kubectl --context $(CLUSTER) get namespace argocd >/dev/null 2>&1; then \
	  echo "Stopping ArgoCD auto-sync so it does not recreate the Gateway"; \
	  kubectl --context $(CLUSTER) -n argocd patch application root --type merge -p '{"spec":{"syncPolicy":{"automated":null}}}'; \
	  kubectl --context $(CLUSTER) -n argocd patch application infracringe --type merge -p '{"spec":{"syncPolicy":{"automated":null}}}'; \
	  kubectl --context $(CLUSTER) delete httproute,gateway --all -n infracringe --ignore-not-found --wait --timeout=5m; \
	else \
	  echo "Cluster not reachable, skipping Gateway deletion"; \
	fi
	@echo "Waiting for load balancers to be deleted..."
	@for i in $$(seq 1 30); do \
	  l=$$(aws elbv2 describe-load-balancers --query "LoadBalancers[?starts_with(LoadBalancerName, 'k8s-')].LoadBalancerArn" --output text); \
	  if [ -z "$$l" ]; then echo "No load balancers left"; exit 0; fi; \
	  sleep 10; \
	done; \
	echo "ERROR: a load balancer still exists after 5 minutes; check it before running destroy"; exit 1
	@echo "Waiting for ExternalDNS to remove api.$(DOMAIN)..."
	@z=$$(aws route53 list-hosted-zones-by-name --dns-name $(DOMAIN) --query "HostedZones[0].Id" --output text); \
	for i in $$(seq 1 18); do \
	  r=$$(aws route53 list-resource-record-sets --hosted-zone-id $$z --query "ResourceRecordSets[?Name==\`api.$(DOMAIN).\`].Type" --output text); \
	  if [ -z "$$r" ]; then echo "DNS record removed"; exit 0; fi; \
	  sleep 10; \
	done; \
	echo "WARNING: api.$(DOMAIN) is still in Route 53 ($$r); ExternalDNS will update it on the next make up"
	@for sg in $$(aws ec2 describe-security-groups --filters Name=tag:elbv2.k8s.aws/cluster,Values=$(CLUSTER) --query "SecurityGroups[].GroupId" --output text); do \
	  echo "Deleting leftover load balancer security group $$sg"; \
	  aws ec2 delete-security-group --group-id $$sg || true; \
	done

status: check-aws ## Show paid platform resources running in AWS now
	@c=$$(aws eks list-clusters --query 'clusters' --output text); echo "EKS clusters: $${c:-none}"
	@i=$$(aws ec2 describe-instances --filters Name=tag:eks:cluster-name,Values=$(CLUSTER) Name=instance-state-name,Values=pending,running --query 'Reservations[].Instances[].InstanceId' --output text); echo "EKS nodes:    $${i:-none}"
	@n=$$(aws ec2 describe-nat-gateways --filter Name=tag:Project,Values=$(PROJECT) Name=state,Values=pending,available --query 'NatGateways[].NatGatewayId' --output text); echo "NAT gateways: $${n:-none}"
	@e=$$(aws ec2 describe-addresses --filters Name=tag:Project,Values=$(PROJECT) --query 'Addresses[].PublicIp' --output text); echo "Elastic IPs:  $${e:-none}"
	@v=$$(aws ec2 describe-vpcs --filters Name=tag:Project,Values=$(PROJECT) --query 'Vpcs[].VpcId' --output text); echo "VPCs:         $${v:-none}"
	@r=$$(aws rds describe-db-instances --query "DBInstances[?TagList[?Key=='Project' && Value=='$(PROJECT)']].[DBInstanceIdentifier,DBInstanceStatus]" --output text); echo "RDS:          $${r:-none}"
