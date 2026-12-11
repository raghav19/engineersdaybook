# The recipes of a Terraform component. Its justfile imports this file.
# Run `just config <region>` first. REGION selects the config, default us-east-1.

set quiet
set fallback
set shell := ['bash', '-euo', 'pipefail', '-c']

root := parent_directory(parent_directory(source_directory()))
name := file_name(justfile_directory())
region := env('REGION', 'us-east-1')
config := root / 'build' / region / 'config.json'

# Connect to the state in S3: <region>/<component>.tfstate (ADR 0015).
tf-init *args='-reconfigure':
    terraform init -input=false {{ args }} \
      -backend-config="bucket=$(jq -r .state_bucket {{ config }})" \
      -backend-config="key={{ region }}/{{ name }}.tfstate" \
      -backend-config="region=$(jq -r .state_region {{ config }})"

# Check the code with no backend, so no AWS access is needed. prek and CI run it. Terraform keeps the backend of an earlier tf-init.
tf-validate:
    terraform init -input=false -backend=false
    terraform validate

# Terraform warns for each config name that this component does not use.
tf-plan *args: tf-init tf-validate
    terraform plan -input=false -compact-warnings -var-file={{ config }} {{ args }}

tf-apply *args: tf-init tf-validate
    terraform apply -compact-warnings -var-file={{ config }} {{ args }}

tf-destroy *args: tf-init
    terraform destroy -compact-warnings -var-file={{ config }} {{ args }}
