#!/usr/bin/env bats
# Tests lib/hooks/module.sh with a fake check script and two fake modules.
# prek runs it in code/gpu-inference/ (code/gpu-inference/prek.toml).

# "run -0" and "run -1" check the exit code. bats knows them from version 1.5.0.
bats_require_minimum_version 1.5.0

# Before each test: two fake modules, and a check that prints its folder and fails in "bad".
# Not in /tmp: /tmp in the sandbox is noexec.
setup() {
  wrapper="$PWD/lib/hooks/module.sh"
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

@test "module.sh runs the check once in each module, from any depth of path" {
  # Two changed paths in one module. One path is in tests/, one level deeper.
  run -0 "$wrapper" check.sh modules/a/good/spec.yaml modules/a/good/tests/terraform.tfvars
  # check.sh prints its folder. One "good" means one run, in the module folder.
  [ "$output" = "good" ]
}

@test "module.sh checks each module, and fails when one module fails" {
  # The check fails in bad. sort puts bad first, so good runs after a failure.
  run -1 "$wrapper" check.sh modules/a/bad/main.tf modules/a/good/main.tf
  # Both folder names are in the output, so the check ran in both modules.
  [[ "$output" == *"bad"* ]]
  [[ "$output" == *"good"* ]]
}
