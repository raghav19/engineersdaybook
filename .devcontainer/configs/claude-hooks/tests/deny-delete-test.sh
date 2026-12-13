#!/usr/bin/env bash
# Tests deny-delete.sh with sample tool inputs. prek runs it when a hook script changes.
set -euo pipefail

hook="$(dirname "$0")/../deny-delete.sh"
fail=0

# check <expected: deny|allow> <tool_input JSON>
check() {
  out=$(jq -n --argjson ti "$2" '{tool_input: $ti}' | "$hook")
  got=allow
  [ -n "$out" ] && got=$(jq -r .hookSpecificOutput.permissionDecision <<<"$out")
  if [ "$got" != "$1" ]; then
    echo "FAIL: want $1, got $got: $2"
    fail=1
  fi
}

check deny '{"command": "terraform destroy -var-file=x.json"}'
check deny '{"command": "terraform -chdir=components/network apply -auto-approve -destroy"}'
check deny '{"command": "terraform state rm aws_s3_bucket.state"}'
check deny '{"command": "terraform state pull"}'
check deny '{"command": "terraform output -json"}'
check deny '{"command": "terraform show -json plan.tfplan"}'
check deny '{"command": "cd code/gpu-inference && just down"}'
check deny '{"command": "just tf-destroy"}'
check deny '{"command": "aws ec2 terminate-instances --instance-ids i-1"}'
check deny '{"command": "aws s3 rm s3://bucket/key"}'
check deny '{"command": "aws ecr delete-repository --repository-name vllm"}'
check deny '{"command": "kubectl -n vllm delete pod x"}'
check deny '{"command": "flux delete kustomization apps"}'
check deny '{"code": "await call_boto3(service_name=\"s3\", operation_name=\"DeleteBucket\")"}'

# The hook is a deny list: each other command passes. These cases check that it does not deny too much.
check allow '{"command": "terraform plan -var-file=x.json"}'
check allow '{"command": "terraform validate"}'
check allow '{"command": "terraform output"}'
check allow '{"command": "terraform state list"}'
check allow '{"command": "just tf-plan"}'
check allow '{"command": "aws s3 ls"}'
check allow '{"command": "kubectl get pods"}'
check allow '{"command": "git log | grep destroy"}'
check allow '{"code": "await call_boto3(service_name=\"s3\", operation_name=\"ListBuckets\")"}'
check allow '{"command": "git commit -m \"Delete old file\""}'
check allow '{"file_path": "/x/main.tf"}'

exit "$fail"
