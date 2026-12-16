# The recipes of a Terraform root. Its justfile imports this file.
# The root gives its values and its backend in HCL (ADR 0018).

set quiet
set fallback
set shell := ['bash', '-euo', 'pipefail', '-c']

name := file_name(justfile_directory())

# Connect to the state in S3. The backend block of the root gives the bucket, the key and the region.
tf-init *args='-reconfigure':
    terraform init -input=false {{ args }}

# Check the code with no backend, so no AWS access is needed. prek and CI run it. Terraform keeps the backend of an earlier tf-init.
tf-validate:
    terraform init -input=false -backend=false
    terraform validate

tf-plan *args: tf-init tf-validate
    terraform plan -input=false -compact-warnings {{ args }}

tf-apply *args: tf-init tf-validate
    terraform apply -compact-warnings {{ args }}

tf-destroy *args: tf-init
    terraform destroy -compact-warnings {{ args }}
