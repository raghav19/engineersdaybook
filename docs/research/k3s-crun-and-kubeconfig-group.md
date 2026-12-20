# k3s: crun as the default runtime, and a group for the admin kubeconfig

Question: How does a k3s config drop-in make `crun` the default runtime? How does it limit the admin kubeconfig to one group? Does the mode value need quotes? How do you see that a pod runs with `crun`? For `code/agent-ops/clusters/k3s/config.yaml.d/agent-ops.yaml`.

Source: read on 2026-12-20. `k3s-io/docs` `main` (`docs/advanced.md`, `docs/installation/configuration.md`, `docs/cli/server.md`). `k3s-io/k3s` `master` (`pkg/configfilearg/parser.go`, `pkg/cli/cmds/server.go`, `pkg/server/server.go`, `pkg/agent/templates/templates.go`). `containerd/containerd` `main` (`internal/cri/server/container_status.go`, `api/types/runc/options/oci.proto`). No live k3s was available.

Related: [sandbox-least-privilege-kubeconfig](sandbox-least-privilege-kubeconfig.md): agrees that a mode with `--write-kubeconfig-group` lets one group read the kubeconfig. This note adds the quote trap of the mode value.

Evidence tags: [doc] a docs page that we read. [src] source code that we read. [unverified] not run on a live k3s.

## Findings

1. k3s loads `/etc/rancher/k3s/config.yaml`, then `/etc/rancher/k3s/config.yaml.d/*.yaml` in alphabetical order. A drop-in works without `config.yaml`. [doc] `configuration.md`, "Configuration File"
2. k3s finds `crun` on the `PATH` of the service when it starts. It has RuntimeClass definitions for each supported runtime. `--default-runtime` (or `default-runtime:` in the config file) replaces `runc` as the default. [doc] `advanced.md`, "Alternative Container Runtime Support"
3. With a default runtime, k3s writes `default_runtime_name = "<name>"` into `/var/lib/rancher/k3s/agent/etc/containerd/config.toml`. For each runtime that it finds, it writes a runtime entry with `BinaryName` set to the path of the binary. [src] `templates.go`
4. The docs check a found runtime with `grep <runtime> /var/lib/rancher/k3s/agent/etc/containerd/config.toml`. [doc] `advanced.md`, NVIDIA section
5. `write-kubeconfig-mode` and `write-kubeconfig-group` are string flags (`K3S_KUBECONFIG_MODE`, `K3S_KUBECONFIG_GROUP`). [src] `cmds/server.go`
6. k3s parses the mode with `strconv.ParseInt(mode, 8, 0)`. It sets the mode and the group each time it writes the kubeconfig, so a restart applies a new value. Without a mode, it sets `0600`. A bad group gives an error in the log, not a failed start. [src] `server.go`
7. The config parser uses `gopkg.in/yaml.v2` (YAML 1.1) and converts each value to a string. YAML 1.1 reads a bare `0640` as the octal number 416. k3s then parses `"416"` as octal, which is mode `0416`. So write the mode with quotes: `"0640"`. The docs example also uses `"0644"`. [src] `parser.go` [doc] `configuration.md` [inference]
8. `crictl inspect` shows `runtimeType` and `runtimeOptions` for a container. For the runc shim, `runtimeOptions` holds `binary_name`. So `crictl inspect <id> | grep binary_name` shows the binary of the runtime. [src] `container_status.go`, `oci.proto` [unverified]

## Not verified

- The exact output of `crictl inspect` on a k3s node with `crun`. [unverified]
- That the k3s RuntimeClass `crun` exists before you install `crun`. [unverified]
