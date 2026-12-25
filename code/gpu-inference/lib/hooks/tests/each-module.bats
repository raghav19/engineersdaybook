#!/usr/bin/env bats
# Tests lib/hooks/each-module.sh with a fake check script and two fake modules.
# prek runs it in code/gpu-inference/ (code/gpu-inference/prek.toml).

# "run -0" and "run -1" check the exit code. bats knows them from version 1.5.0.
bats_require_minimum_version 1.5.0

# Before each test: two fake modules, and a check that prints its folder and fails in "bad".
# Not in /tmp: /tmp in the sandbox is noexec.
setup() {
  wrapper="$PWD/lib/hooks/each-module.sh"
  work=$(mktemp -d -p "$PWD/lib/hooks/tests")
  mkdir -p "$work/modules/a/good/tests" "$work/modules/a/bad"
  # The quoted EOF keeps $PWD for the run of check.sh.
  cat >"$work/check.sh" <<'EOF'
#!/usr/bin/env bash
basename "$PWD"
[ "$(basename "$PWD")" != bad ]
EOF
  chmod +x "$work/check.sh"
  cd "$work"
}

# After each test, also after a failed test.
teardown() {
  rm -rf "$work"
}

@test "each-module runs the check once in each module, from any depth of path" {
  run -0 "$wrapper" check.sh modules/a/good/spec.yaml modules/a/good/tests/terraform.tfvars
  [ "$output" = "good" ]
}

@test "each-module checks each module, and fails when one module fails" {
  run -1 "$wrapper" check.sh modules/a/bad/main.tf modules/a/good/main.tf
  [[ "$output" == *"bad"* ]]
  [[ "$output" == *"good"* ]]
}
