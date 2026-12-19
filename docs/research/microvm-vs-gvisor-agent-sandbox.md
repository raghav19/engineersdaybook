# MicroVM or gVisor for the agent sandbox: Firecracker, Kata Containers and Cloud Hypervisor

Question: Can the agent sandbox use Firecracker or Kata Containers (a microVM) in place of gVisor (`runsc`, `systrap`)? Is a microVM lighter, faster for IO and system calls, and more secure? The host is a cloud KVM guest (AMD EPYC, 16 vCPU, Debian 13, kernel 6.12) with no `/dev/kvm`.

Source: Primary sources only. Kata Containers `4.4.0` (docs, `versions.yaml`, config templates, security advisories). Firecracker `v1.18.0` (docs). Cloud Hypervisor `v55.0` (README). firecracker-containerd `main` at `6052d72`. gVisor `release-20261130.0` (docs, blog, NVD). QEMU `v11.1.3` (`cpu.c`) and the QEMU security page. The Linux KVM docs. The Docker Engine docs. AWS and Google Cloud nested virtualization docs. Four papers: VEE '20, NSDI '20, Middleware '21, ASPLOS '20. Research date: 2026-12-04. Local repo state: `main` at `b23e2a7`, plus the unmerged branch `sandbox-cpus-8` at `e5fa22f`.

Related: [podman-sandbox-runtimes](podman-sandbox-runtimes.md) has the gVisor platforms and `krun`. [agent-sandbox-devcontainer-spike](agent-sandbox-devcontainer-spike.md) has the Docker networks. [agent-sandbox-memory-footprint](agent-sandbox-memory-footprint.md) has the gVisor memory. [agent-benchmark-low-memory](agent-benchmark-low-memory.md) has the Kata pod overhead. [agent-sandbox-build-capability](agent-sandbox-build-capability.md) covers Kata and builds. [microvm-workload-attestation-spire](microvm-workload-attestation-spire.md) covers Kata vsock and virtiofs. [agent-substrate](agent-substrate.md) says the microVM class needs `/dev/kvm`. The handoff is `docs/handoff/sandbox-lag-gvisor-2026-12-04.md`.

Related: [agent-sandbox-claude-process-sandbox](agent-sandbox-claude-process-sandbox.md): measures the speed cost of gVisor against `runc`, and what a process sandbox for Claude needs in its place.
Related: [rootless-runtime-for-sandbox](rootless-runtime-for-sandbox.md): Kata 4.5.0 has a rootless VMM mode, but the shim and `virtiofsd` still run as root (2026-12-19).

Evidence tags: **[doc]** is an official doc page, README or blog post. **[src]** is source code or a config template at the version named. **[advisory]** is a GitHub security advisory or an NVD record. **[issue]** is a GitHub issue. **[paper]** is a peer-reviewed paper. **[measured]** is a read-only command on this host on 2026-12-04. **[repo]** is a file or commit in this repo. **[secondary]** is a user report. I use it as a hint, never as proof. **[inference]** is my own conclusion. Every tag except **[secondary]** and **[inference]** means that I read the claim in the primary source.

I changed no setting. I started no container. I did not touch the compose project `sandbox`. I did not change the Docker daemon. The permission system denied a request to run `docker info`. I did not retry it.

## Assumptions

1. "This host" means the Debian 13 VM that I read. Its `/etc/docker/daemon.json` defines `runsc-uds` and `runsc-builder`, and `runsc` is `release-20261130.0`. [measured]
2. The `.devcontainer/README.md` says the host is Arch Linux. The note [podman-sandbox-runtimes](podman-sandbox-runtimes.md) says `/dev/kvm` exists on its Arch host, and `krun` ran there. So there are two hosts. The answer below is for the Debian VM. On a host with `/dev/kvm`, the nested-virtualization cost goes away. [repo]
3. "Lighter" means RAM and CPU per sandbox, not image size.
4. I do not know the cloud provider. I list the flags of two providers.

## Verdict

1. **Stay on gVisor.** A microVM cannot start on this host today. It has no `/dev/kvm` and no `svm` CPU flag. [measured]
2. **Firecracker with Docker is a dead end.** firecracker-containerd is archived and deprecated since 2026-11-10. Kata with Firecracker has no file sharing, no hotplug, and an open bug with Docker. [doc] [issue]
3. **Kata with QEMU or Cloud Hypervisor could work with Docker.** It needs nested virtualization. It breaks the shared Unix socket between the agent and the builder. [inference]
4. **It would not be lighter.** Each sandbox gets a guest kernel, a VMM, a shim and `virtiofsd`. On a nested host, each VM exit costs about 24 times more (an Intel measurement). [paper] [inference]
5. **It would not be clearly more secure.** The 2026 advisories show serious bugs in both models. gVisor itself says that virtualization hardware alone does not make a system more secure. [advisory] [doc]
6. **Nothing shows that gVisor causes the typing lag.** The cause found so far is CFS quota throttling at `cpus: 4`. A microVM does not remove that cause. [repo] [inference]
7. **Test later**, only after the provider enables nested virtualization. The smallest test is in section 6.

## Versions read (2026-12-04)

| Project | Latest | Date | Source |
|---|---|---|---|
| Kata Containers | `4.4.0` | 2026-11-17 | [release](https://github.com/kata-containers/kata-containers/releases/tag/4.4.0) [doc] |
| Firecracker | `v1.18.0` | 2026-11-09 | [release](https://github.com/firecracker-microvm/firecracker/releases/tag/v1.18.0) [doc] |
| Cloud Hypervisor | `v55.0` | 2026-11-19 | [release](https://github.com/cloud-hypervisor/cloud-hypervisor/releases/tag/v55.0) [doc] |
| firecracker-containerd | no release, no tag | archived 2026-11-10 | [README](https://github.com/firecracker-microvm/firecracker-containerd) [doc] |
| gVisor | `release-20261130.0` | 2026-12-02 | [releases](https://github.com/google/gvisor/releases) [doc] |

Kata `4.4.0` bundles Firecracker `v1.17.0`, Cloud Hypervisor `v54.1`, QEMU `v11.1.3`, `virtiofsd` `v1.14.0` and a guest kernel `v6.18.62`. [src] [`versions.yaml`](https://github.com/kata-containers/kata-containers/blob/4.4.0/versions.yaml) So Kata is one release behind Firecracker and Cloud Hypervisor.

The firecracker-containerd README says: "As of November 10 2026, this project is no longer maintained." The last commit is `6052d72`, "Deprecate repo (#889)". It points users to Kata Containers and other projects. [doc]

## 1. Feasibility on this host

### What the host shows

| Check | Result |
|---|---|
| `ls /dev/kvm` | `No such file or directory` |
| `grep -c svm /proc/cpuinfo` | `0` |
| `cat /sys/module/kvm_amd/parameters/nested` | `No such file or directory` |
| `systemd-detect-virt` | `kvm` |
| `lscpu` | `AMD EPYC Processor (with IBPB)`, family 23, model 1, 16 CPUs, hypervisor vendor KVM |
| Kernel | `6.12.38+deb13-cloud-amd64`. The modules `kvm-amd.ko.xz` and `vhost_vsock.ko.xz` exist on disk. |

[measured] The `nested` file is absent because the `kvm_amd` module is not loaded. I could not load it: I ran no `sudo` command.

The CPU name is a QEMU named model. The QEMU source defines "AMD EPYC Processor (with IBPB)" with family 23 and model 1, and the base `EPYC` model lists `CPUID_EXT3_SVM` and `CPUID_SVM_NPT`. [src] [`target/i386/cpu.c`](https://github.com/qemu/qemu/blob/v11.1.3/target/i386/cpu.c) The guest lacks the `svm` flag. So the layer below (L0) removed it. [inference] The real silicon can differ from the model name. [inference]

### What the provider must enable

- The L0 host needs the `kvm_amd` module with `nested=1`. "From Linux kernel v4.20 onwards, the `nested` KVM parameter is enabled by default for Intel and AMD." [doc] [Linux KVM docs](https://docs.kernel.org/virt/kvm/x86/running-nested-guests.html)
- The L1 CPU must show AMD-V. The Linux doc starts the L1 guest with `qemu-kvm -cpu host`. The Kata doc names `host-passthrough` or `host-model` in libvirt. [doc] [Kata install](https://github.com/kata-containers/kata-containers/blob/4.4.0/docs/installation.md)
- Google Cloud: the flag is `--enable-nested-virtualization`. AMD VMs work, except N4D. The L1 hypervisor must be Linux KVM. [doc] [overview](https://docs.cloud.google.com/compute/docs/instances/nested-virtualization/overview), [enabling](https://docs.cloud.google.com/compute/docs/instances/nested-virtualization/enabling)
- AWS: `--cpu-options "NestedVirtualization=enabled"`. The list of supported types has only Intel families (M7i, M8i, C7i, C8i, R7i, R8i, X8i, I7i). It has no AMD type. [doc] [AWS](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/amazon-ec2-nested-virtualization.html)
- The check after the change: `grep -cw svm /proc/cpuinfo` must print a number above 0. `/dev/kvm` must exist. `cat /sys/module/kvm_amd/parameters/nested` must print `1` or `Y`. [doc] [inference]

### Can a microVM run without KVM?

| Runtime | Without `/dev/kvm` | Source |
|---|---|---|
| Firecracker | No. It "requires read/write access to `/dev/kvm`". | [getting-started](https://github.com/firecracker-microvm/firecracker/blob/v1.18.0/docs/getting-started.md) [doc] |
| Cloud Hypervisor | No. It "runs on KVM or MSHV". | [README](https://github.com/cloud-hypervisor/cloud-hypervisor/blob/v55.0/README.md) [doc] |
| Kata Containers | No. "`/dev/kvm` device has to exist". | [Kata install](https://github.com/kata-containers/kata-containers/blob/4.4.0/docs/installation.md) [doc] |
| QEMU with TCG (software emulation) | It runs, but QEMU says: "must not rely on QEMU to provide guest isolation or any security guarantees." | [QEMU security](https://www.qemu.org/docs/master/system/security.html) [doc] |
| gVisor `systrap` (now) | Yes. | [platforms](https://gvisor.dev/docs/architecture_guide/platforms/) [doc] |
| gVisor `kvm` platform | No. | [platforms](https://gvisor.dev/docs/architecture_guide/platforms/) [doc] |

I found no published speed figure for TCG, and no Kata doc that uses TCG. So TCG is not an option: it gives no isolation. [inference]

**This changes the handoff.** The handoff `docs/handoff/sandbox-lag-gvisor-2026-12-04.md` lists gVisor `--platform=kvm` as variant A. It cannot run here. It also would not help on a nested host: "the KVM platform has low overhead system call interception but runs poorly with nested virtualization". The gVisor docs say `systrap` "will often provide better performance in such a setup". [doc] [performance guide](https://gvisor.dev/docs/architecture_guide/performance/), [platforms](https://gvisor.dev/docs/architecture_guide/platforms/)

### Is nested virtualization fast enough?

- Google Cloud: "nested VMs might experience a 10% or greater decrease in performance for workloads that are CPU-bound". [doc]
- AWS tells performance-sensitive users to "evaluate bare metal instances". Firecracker tests only on `.metal` instances. Its docs say "EC2 only supports KVM on `.metal` instance types". [doc] [getting-started](https://github.com/firecracker-microvm/firecracker/blob/v1.18.0/docs/getting-started.md)
- The ASPLOS 2020 paper measured CPU cycles for one VM exit and return (hypercall). A VM costs 1,575. A nested VM costs 37,733. That is 24 times more. A device kick (`DevNotify`) costs 4,984 in a VM and 48,390 in a nested VM. Test conditions: Intel Xeon Silver 4114, with VMCS shadowing, Linux 4.18, QEMU 3.1.0, KVM on KVM. [paper] [DVH, Table 3](https://www.cs.columbia.edu/~nieh/pubs/asplos2020_dvh.pdf)
- I found no published number for AMD nested virtualization, Firecracker, or Kata on a nested cloud host. [inference]
- A microVM on this host would pay two layers: the cloud hypervisor (L0) and KVM in the VM (L1). Each exit goes through both. [inference]

## 2. Fit with the current design

### Does Kata work as a Docker runtime?

- Yes, in part. "Docker supports Kata Containers since 22.06": `docker run --runtime io.containerd.kata.v2`. Podman is not supported. [doc] [Limitations](https://github.com/kata-containers/kata-containers/blob/4.4.0/docs/Limitations.md)
- The Docker page of Kata says: "This guide uses the deprecated Go runtime. Docker v26+ requires Kata Containers 3.29.0 or newer for the Go runtime. Docker support is tested only with QEMU as the VMM." [doc] [how-to-use-kata-with-docker](https://github.com/kata-containers/kata-containers/blob/4.4.0/docs/how-to/how-to-use-kata-with-docker.md)
- The Docker docs list the same form: `docker run --runtime io.containerd.kata.v2 hello-world`. A shim on `PATH` needs no `daemon.json` entry. [doc] [alternative runtimes](https://docs.docker.com/engine/daemon/alternative-runtimes/)
- The Rust runtime (`runtime-rs`) is the default of Kata 4.0. [doc] [runtime-rs README](https://github.com/kata-containers/kata-containers/blob/4.4.0/src/runtime-rs/README.md) The Docker page does not cover it. So the Docker path rests on the deprecated Go runtime and on QEMU. [inference]
- This sandbox runs Docker 29. The Kata page names Docker 26 and later, and no test of 29. Docker 29 uses the containerd image store on new installs. [doc] [Docker storage](https://docs.docker.com/engine/storage/containerd/)

### What breaks or changes

| Feature of the sandbox | gVisor today | Kata with QEMU or Cloud Hypervisor | Kata with Firecracker |
|---|---|---|---|
| Docker Engine runtime | `runsc` registered by `runsc install` | Works with the Go runtime and QEMU. Not tested with Docker 29. [doc] | An open bug: `runtime-rs` and Firecracker panic with the default config, also through Docker. Opened 2026-07-26 on Kata 4.0.0 and 3.32.0. [issue] [13484](https://github.com/kata-containers/kata-containers/issues/13484) |
| Two internal networks, fixed IPs, `inhibit_ipv4` | Netstack in the sentry | Docker still makes the bridge and the veth. Kata joins the veth to a tap with a TC filter. Unsupported: `--net=host`, `--link`, joining the namespace of another container. [doc] [networking](https://github.com/kata-containers/kata-containers/blob/4.4.0/docs/design/architecture/networking.md) The fixed IPs should still work. [inference] | The default model is `tcfilter`. [src] [Makefile](https://github.com/kata-containers/kata-containers/blob/4.4.0/src/runtime/Makefile) |
| Named volume with a Unix socket, shared by two containers | `--host-uds` lets the agent connect to the socket on the host | **Breaks.** A socket file on virtio-fs is an inode inside one guest. The other VM cannot connect to it. [inference] One user report shows `ECONNREFUSED` between two containers. [secondary] [PR 6054](https://github.com/carpenike/k8s-gitops/pull/6054) | Breaks for the same reason. There is also no file sharing. [inference] |
| Bind mounts, with single files | Gofer and `directfs` | virtio-fs is the default. It shares "container volumes, Secrets, ConfigMaps, configuration files". Host regular files are shared. Binds to `/proc/*` are blocked, except eight paths. [doc] [virtio-fs](https://github.com/kata-containers/kata-containers/blob/4.4.0/docs/how-to/how-to-use-virtio-fs-with-kata.md), [Limitations](https://github.com/kata-containers/kata-containers/blob/4.4.0/docs/Limitations.md) | Firecracker has six devices: virtio-net, virtio-balloon, virtio-block, virtio-vsock, a serial console and a keyboard controller. It has no file-sharing device. [doc] [FAQ](https://github.com/firecracker-microvm/firecracker/blob/v1.18.0/FAQ.md) So a host folder or file cannot be shared. [inference] |
| `read_only: true` root | The sentry enforces it | The guest agent applies it. [inference] | "It does not turn OCI `root.readonly` into a read-only root block device." The guest prepares the mounts first. [doc] [read-only block devices](https://github.com/kata-containers/kata-containers/blob/4.4.0/docs/how-to/firecracker-read-only-block-devices.md) |
| `tmpfs` with size caps | Counts against `mem_limit` | The guest kernel makes it. It counts against guest RAM. [inference] | Same as the left cell. [inference] |
| `cpus`, `mem_limit`, `pids_limit` | Docker cgroup. The quota counts the threads of the sentry. [repo] | Kata sizes the VM from the spec: vCPUs = `ceil(quota / period)`. The Go runtime with QEMU hot-plugs CPU and memory by default. `runtime-rs` sizes the VM at start by default. `docker update` works, except block IO weight. [doc] [src] [vcpu handling](https://github.com/kata-containers/kata-containers/blob/4.4.0/docs/design/vcpu-handling-runtime-rs.md), [sizing](https://github.com/kata-containers/kata-containers/blob/4.4.0/docs/how-to/how-to-size-sandbox-overhead-runtime-rs.md), [Makefile](https://github.com/kata-containers/kata-containers/blob/4.4.0/src/runtime/Makefile), [Limitations](https://github.com/kata-containers/kata-containers/blob/4.4.0/docs/Limitations.md) | No hotplug. `static_sandbox_resource_mgmt = true` is the default. The VM size is fixed at start. [src] [Makefile](https://github.com/kata-containers/kata-containers/blob/4.4.0/src/runtime/Makefile) |
| Host cgroup of the VM | The container cgroup holds the sentry | For Docker, the shim makes `/kata_<ID>`. The default is `sandbox_cgroup_only = false`. It is not clear that the Docker limit bounds the VMM. [doc] [src] [host-cgroups](https://github.com/kata-containers/kata-containers/blob/4.4.0/docs/design/host-cgroups.md) | Same as the left cell. |
| `docker exec -it`, healthchecks, `--init` | Work | The guest agent runs `exec`. The Limitations page lists no problem. I expect it to work. Not tested. [inference] | Not tested. |
| `cap_drop`, `no-new-privileges`, seccomp | The sentry gets the Docker profile (`--oci-seccomp`) [repo] | The config template has `disable_guest_seccomp = true`. So the Docker seccomp profile is not applied in the guest by default. [src] [`configuration-qemu.toml.in`](https://github.com/kata-containers/kata-containers/blob/4.4.0/src/runtime/config/configuration-qemu.toml.in), [Makefile](https://github.com/kata-containers/kata-containers/blob/4.4.0/src/runtime/Makefile) | Same default. [src] |
| Per-service `runtime:` in Compose | `runtime: runsc-uds` | `runtime: io.containerd.kata.v2` should work. [inference] | Needs a shim for `kata-fc`, `ctr` and the `devmapper` snapshotter in the Kata guide. The Docker docs do not list `devmapper`. [doc] |

### Firecracker through Kata or firecracker-containerd

- **firecracker-containerd** is dead: archived on 2026-11-10, with no release. [doc]
- **Kata with Firecracker** (`kata-fc`) works through `ctr` and a `devmapper` thin pool in the Kata guide. It needs a block device as the store for each VM. [doc] [Firecracker guide](https://github.com/kata-containers/kata-containers/blob/4.4.0/docs/how-to/how-to-use-kata-containers-with-firecracker.md)
- The Kata FC config has `static_sandbox_resource_mgmt = true` and no virtio-fs. [src] Eight block slots exist for each VM. One is read-only by default. The slots also use interrupt lines, and an eighth network card can stop the VM from starting. [doc] [read-only block devices](https://github.com/kata-containers/kata-containers/blob/4.4.0/docs/how-to/firecracker-read-only-block-devices.md)
- Firecracker now has memory hotplug and a developer-preview PCI hotplug. [doc] [README](https://github.com/firecracker-microvm/firecracker/blob/v1.18.0/README.md) Kata does not use them in the FC template that I read. [src]
- Cloud Hypervisor supports "CPU, memory, PCI hotplug". [doc] [README](https://github.com/cloud-hypervisor/cloud-hypervisor/blob/v55.0/README.md) Kata uses virtio-fs with it. [src] The Docker page tests only QEMU. [doc]

## 3. Performance against gVisor systrap

No primary source measures current gVisor (`systrap`, `directfs`) against a current microVM on a nested host. The papers below ran on bare metal with older versions. Use them as direction, not as a forecast.

| Topic | gVisor | microVM | Source |
|---|---|---|---|
| System call | `systrap` uses `SECCOMP_RET_TRAP`. The docs give charts, not numbers. | The guest kernel runs the call with no VM exit. [inference] | [platforms](https://gvisor.dev/docs/architecture_guide/platforms/) [doc] |
| Nested host | `systrap` is the advised platform in a VM. | Each exit costs 24 times more (section 1). A timer, an IPI or a virtio kick causes an exit. | [doc] [paper] |
| File IO | `directfs` is the default. `stat` is "more than 2x faster". The workloads were 12% shorter. It skips the gofer RPC. | Kata uses virtio-fs. DAX is off by default (`virtio_fs_cache_size = 0`), and `cache = auto`. Firecracker has block devices only. | [directfs blog](https://gvisor.dev/blog/2023/06/27/directfs/) [doc], [Makefile](https://github.com/kata-containers/kata-containers/blob/4.4.0/src/runtime/Makefile) [src] |
| File IO, papers | VEE '20 (bare metal, KVM platform, `release-20200127.0`): a bit slower for small files. Middleware '21 (dual EPYC 7542, Ubuntu 20.04): gVisor and Kata are the slow platforms. "gVisor performance ... is severely hampered by the use of both the 9P protocol and separate Gofer". Both predate `directfs`. | In the same paper, Kata with virtio-fs "significantly outperforms" 9P. Firecracker block IO ran fast in VEE '20 because it did not flush to disk. | [VEE '20](https://pages.cs.wisc.edu/~swift/papers/vee20-isolation.pdf), [Middleware '21](https://arxiv.org/abs/2110.11462) [paper] |
| Network | VEE '20: 0.805 Gbps for one stream, 3.294 Gbps in total. Middleware '21: the 90th percentile response time is 3 to 4 times that of the others. | Firecracker has "high network latency" (VEE '20). It reached about 15 Gb/s, while the host reached 44 Gb/s (NSDI '20, `m5d.metal`). | [paper] |
| CPU | "All containers, including secure containers, perform on-par with native for CPU-bound tasks" (Middleware '21). | Firecracker states `> 95%` of bare metal. The test is "pending". | [paper] [doc] [SPECIFICATION](https://github.com/firecracker-microvm/firecracker/blob/v1.18.0/SPECIFICATION.md) |
| Boot | Not measured by these papers. A runsc sandbox adds about 20 MB on an empty container. [repo] | Firecracker: `<= 125 ms` with a minimal guest, 1 vCPU and 128 MiB. Kata and LXC: "typically take over 600 ms" (Middleware '21). | [doc] [paper] |
| Memory per sandbox | About +19.6 MB for `sleep`, and +47 MB for `node`. [repo] | The Firecracker VMM uses `<= 5 MiB` at 128 MiB of guest RAM. The guest kernel and agent come on top. The Kata default VM is 2048 MiB. The Kata Pod Overhead example is 120Mi and 250m. [doc] [src] | [SPECIFICATION](https://github.com/firecracker-microvm/firecracker/blob/v1.18.0/SPECIFICATION.md), [Makefile](https://github.com/kata-containers/kata-containers/blob/4.4.0/src/runtime/Makefile) |
| Memory return | See [agent-sandbox-memory-footprint](agent-sandbox-memory-footprint.md). | Balloon and free-page reporting exist in Firecracker. In Kata, `reclaim_guest_freed_memory = false` is the default. | [balloon](https://github.com/firecracker-microvm/firecracker/blob/v1.18.0/docs/ballooning.md) [doc], [`configuration-qemu.toml.in`](https://github.com/kata-containers/kata-containers/blob/4.4.0/src/runtime/config/configuration-qemu.toml.in) [src] |
| Density | Not measured here. | Firecracker: up to 150 microVMs per second per host. Kata keeps the guest RAM in `/dev/shm`, and the default cap is 50% of host RAM. | [NSDI '20](https://www.usenix.org/system/files/nsdi20-paper-agache.pdf) [paper], [virtio-fs](https://github.com/kata-containers/kata-containers/blob/4.4.0/docs/how-to/how-to-use-virtio-fs-with-kata.md) [doc] |
| `pty` latency | No benchmark found. | No benchmark found. A keystroke crosses the vsock between the shim and the agent. [inference] | |

Test conditions of the papers. VEE '20: CloudLab bare metal, Ubuntu 18.04 kernel 5.4.13, Firecracker `v0.19.1`. NSDI '20: EC2 `m5d.metal`, Xeon Platinum 8175M, Ubuntu 18.04, kernel 4.15. Middleware '21: dual-socket EPYC 7542, 256 GiB, Ubuntu 20.04. The gVisor performance guide used a GCE `n1-standard-4`, Debian 9, kernel 4.19, and the `ptrace` platform. It gives no date. [paper] [doc]

**What it means.** A guest kernel should run system calls faster than a Go kernel that traps them. [inference] On this host, the nested layer adds cost to each exit. A VM exit of 37,733 cycles is about 12 microseconds at 3 GHz. [inference] That is small for one keystroke. It is large for a loop with thousands of exits per second. [inference] A microVM is therefore not lighter here, and I cannot show that it is faster. [inference]

## 4. Security

| Topic | gVisor | Kata with QEMU, Cloud Hypervisor or Firecracker |
|---|---|---|
| Model | A Go kernel (the sentry) in a host process. "No system call is passed through directly to the host." It has no device emulation. [doc] [security](https://gvisor.dev/docs/architecture_guide/security/) | A guest Linux kernel, a VMM, and KVM in the host kernel. Firecracker treats "all vCPU threads" as malicious. It uses a seccomp filter on each thread and a jailer. [doc] [design](https://github.com/firecracker-microvm/firecracker/blob/v1.18.0/docs/design.md) |
| Host system calls | VEE '20 counted allowed calls out of 350: gVisor 53 (68 with host networking), Firecracker 36. [paper] | Firecracker alone: 36 (VEE '20). I found no count for Kata with QEMU. |
| What the guest reaches | The sentry, the gofer or `directfs`, and the network device of the container. [inference] | The VMM device models, `virtiofsd`, the vsock to the shim, and `vhost-net` and `vhost-vsock` in the host kernel. Kata needs the two `vhost` modules. [doc] [Kata install](https://github.com/kata-containers/kata-containers/blob/4.4.0/docs/installation.md) |
| Side channels | "gVisor does not provide protection against hardware side channels." [doc] | Firecracker "is not able to mitigate host's hardware vulnerabilities". [doc] [prod-host-setup](https://github.com/firecracker-microvm/firecracker/blob/v1.18.0/docs/prod-host-setup.md) |
| QEMU | | QEMU treats only KVM virtualization as security-sensitive. "vhost-user/vfio-user backends" are not a security boundary. [doc] [QEMU security](https://www.qemu.org/docs/master/system/security.html) |
| Official view | "One should not assume that the mere use of virtualization hardware makes a system more or less secure". [doc] | |

### Advisories in 2026

| Project | Advisory | Severity | Summary |
|---|---|---|---|
| gVisor | [CVE-2026-95702](https://nvd.nist.gov/vuln/detail/CVE-2026-95702) | CVSS 8.5 | Use-after-free in the VFS. Code execution in the sentry process. The sentry stays confined by seccomp and namespaces. Fixed in `20260831.0`. [advisory] |
| gVisor | [CVE-2026-96812](https://nvd.nist.gov/vuln/detail/CVE-2026-96812) | CVSS 8.8 | A `/dev/cuse` node in a container image gave root on the host. It needs the right to deploy the image. [advisory] |
| gVisor | [CVE-2025-2713](https://nvd.nist.gov/vuln/detail/CVE-2025-2713) | CVSS 6.8 | Local privilege escalation in `runsc`. [advisory] |
| Kata | [CVE-2026-47243](https://github.com/kata-containers/kata-containers/security/advisories/GHSA-2gv2-cffp-j227) | critical | `runtime-rs` ran `virtiofsd` as root with `--sandbox none --seccomp none`. Guest root could write host cron files, so guest root became host root. [advisory] |
| Kata | [CVE-2026-44210](https://github.com/kata-containers/kata-containers/security/advisories/GHSA-rr59-xxvx-96qr) | medium | A pod annotation injected `virtiofsd` arguments. It served the whole host root into the guest. [advisory] |
| Kata | [CVE-2026-50540](https://github.com/kata-containers/kata-containers/security/advisories/GHSA-mp2j-xm59-qfgw) | critical | A pod annotation named any config file on the host. [advisory] |
| Kata | [GHSA-hjjf-cq78-fj3h](https://github.com/kata-containers/kata-containers/security/advisories/GHSA-hjjf-cq78-fj3h) | medium | With Firecracker, read-only block devices were writable in the guest. [advisory] |
| Firecracker | [CVE-2026-5747](https://github.com/firecracker-microvm/firecracker/security/advisories/GHSA-776c-mpj7-jm3r) | high | A root guest changed the queue size of virtio-pci and wrote out of bounds. [advisory] |
| Firecracker | [CVE-2026-122192](https://github.com/firecracker-microvm/firecracker/security/advisories/GHSA-48ww-rqpp-2mgm) | high | After a failed memory discard, a root guest could read the memory of the Firecracker process. [advisory] |
| Cloud Hypervisor | [CVE-2026-45782](https://github.com/cloud-hypervisor/cloud-hypervisor/security/advisories/GHSA-f47p-p25q-83rh) | high | Use-after-free in virtio-block. Also a QCOW file leak and a virtio-pmem use-after-free in 2026. [advisory] |

The GitHub advisory list of `google/gvisor` is empty. The NVD keyword search for "gvisor" found 11 records. [advisory] Kata has 15 published advisories, Firecracker 3 and Cloud Hypervisor 4. The counts do not compare, because the projects publish in different ways. I did not search QEMU in NVD: the keyword search gave no usable count. [inference]

The host runs `release-20261130.0`. That is later than the fix of CVE-2026-95702. I did not check the commit of CVE-2026-96812 against the release. [inference]

Many Kata advisories need a pod annotation. `compose.yaml` mounts no Docker socket in the agent, so an attacker in the guest cannot set annotations. [repo] [inference] The `virtiofsd` bug of CVE-2026-47243 needs only guest root. I did not check that Kata `4.4.0` holds the fix. [inference]

### The egress design

- **No change.** The wall is the Docker internal network, `inhibit_ipv4` and the proxy at a fixed IP. Both runtimes sit behind it. The proxies stay on runc. The secrets stay in the proxy. [repo] [inference]
- **A microVM adds a guest kernel on the bridge.** A guest that gets kernel root can send raw Ethernet frames on the `/29`. gVisor has raw sockets off by default (see [podman-sandbox-runtimes](podman-sandbox-runtimes.md)). Only the agent and the proxy share that network, so the exposure is small. [inference]
- **The Docker seccomp profile is off in the guest by default** (section 2). [src]
- **Nested virtualization adds a layer to trust.** The L1 kernel and its KVM become part of the host that you secure. AWS says the customer is responsible for "security in the cloud", including the hypervisor in the instance. [doc] [inference]

## 5. Effect on the typing lag

- The handoff does not prove that gVisor causes the lag. The first lead is the gVisor cost. The second is many active agents. The handoff first ruled out the CPU limit, from one snapshot that used 28% of the limit. The later commit below contradicts that. [repo]
- The commit `e5fa22f` on the branch `sandbox-cpus-8` says that the CFS quota counts the threads of the gVisor kernel. At `cpus: 4`, "10% of the busy periods were throttled, and each throttle froze the whole sandbox". At `cpus: 8` the throttle count was near 0. [repo] This is the root cause found so far. It is not yet merged.
- A microVM does not remove this cause. Kata sets the vCPU count from the quota. The vCPU threads still run in a host cgroup. Whether Docker applies the quota to them is not clear (section 2). [inference]
- A microVM can add cost. A keystroke, an output chunk and a timer tick each cause exits, and on this host each exit is 24 times dearer. [inference]
- The `kvm` platform of gVisor is not an option on this host (section 1).
- The cheapest check that tells whether gVisor matters is to run the same agent image for a short time under `runc`. If the lag stays, gVisor is not the cause. This removes the isolation. Run it only as a measurement. [inference]

## 6. Recommendation and the smallest test

**Stay on gVisor.** Merge the `cpus: 8` change and measure the lag again. Test a microVM later, only if all of these hold:

1. The provider enables nested virtualization on AMD, and the three checks in section 1 pass.
2. Kata documents Docker with `runtime-rs`, or the owner accepts the deprecated Go runtime with QEMU.
3. The builder link has a design that needs no shared Unix socket.
4. A real need exists: a gVisor compatibility gap (for example nested Podman, or the `HERDR_PROCESS_DETECTION` workaround for Herdr issue 1982), or a policy for hardware isolation.

TODO: Try Kata with QEMU on a host that has `/dev/kvm`. The check is test 3 below, with the socket test and the CPU table passing.

### Test 0: the host (read-only, no sudo)

```sh
grep -cw svm /proc/cpuinfo
ls -l /dev/kvm
cat /sys/module/kvm_amd/parameters/nested
```

Pass: a number above 0, a character device, and `1` or `Y`. Today it fails. Stop here. Ask the provider to enable nested virtualization (section 1).

### Test 1: Kata starts (needs `sudo`, no Docker restart)

```sh
d=$(mktemp -d) && cd "$d"
curl -fsSLO https://github.com/kata-containers/kata-containers/releases/download/4.4.0/kata-go-static-4.4.0-amd64.tar.zst
tar -xf kata-go-static-4.4.0-amd64.tar.zst && sudo mv opt/kata /opt/
sudo ln -s /opt/kata/bin/containerd-shim-kata-v2 /usr/local/bin/
sudo modprobe vhost_vsock vhost_net
docker run --rm --runtime io.containerd.kata.v2 alpine uname -r
```

Pass: the kernel is `6.18.x` and not `6.12.38+deb13-cloud-amd64`. That proves a guest kernel. The release lists no checksum file in the assets that I read. If Docker reports an unknown runtime, add `runtimeType` in `daemon.json` as in the Kata Docker page, and run `systemctl reload docker`.

### Test 2: the sandbox features (throwaway names, not the project `sandbox`)

```sh
R=io.containerd.kata.v2
docker network create --internal -o com.docker.network.bridge.inhibit_ipv4=true --subnet 10.201.0.0/29 kt-net
docker run -d --name kt-a --runtime $R --network kt-net --ip 10.201.0.3 --read-only \
  --tmpfs /tmp:size=64m --cap-drop ALL --security-opt no-new-privileges:true --init \
  --cpus 8 --memory 6g --memory-swap 6g --pids-limit 2048 \
  --health-cmd 'test -e /tmp' --health-interval 2s alpine sleep infinity
docker inspect -f '{{.State.Health.Status}}' kt-a
docker exec -it kt-a sh -c 'nproc; grep MemTotal /proc/meminfo; touch /x; ip -4 addr show eth0'
docker stats --no-stream kt-a
```

Pass: `healthy`. `nproc` prints 8. `touch /x` fails with a read-only error. The IP is `10.201.0.3`. `docker stats` shows a CPU and memory value of the sandbox, not of the shim only. Clean up with `docker rm -f kt-a` and then `docker network rm kt-net`.

### Test 3: the shared Unix socket (the expected break)

```sh
docker volume create kt-sock
for r in runc io.containerd.kata.v2; do
  docker run -d --name kt-s --runtime $r -v kt-sock:/s python:3-alpine \
    python -c "import socket,os;p='/s/x.sock';os.path.exists(p) and os.unlink(p);s=socket.socket(socket.AF_UNIX);s.bind(p);s.listen();import time;time.sleep(30)"
  sleep 3
  docker run --rm --runtime $r -v kt-sock:/s python:3-alpine \
    python -c "import socket;s=socket.socket(socket.AF_UNIX);s.connect('/s/x.sock');print('connected')"
  docker rm -f kt-s
done
docker volume rm kt-sock
```

Pass for a switch: `connected` for both runtimes. Expected: `connected` for `runc`, and `ConnectionRefusedError` for Kata. If Kata fails, the builder link needs a new design.

### Test 4: speed, with the same image and limits

```sh
for r in runsc-uds io.containerd.kata.v2; do echo "== $r"
  docker run --rm --runtime $r --cpus 8 --memory 6g python:3-alpine python -c \
    "import os,time;n=2000000;t=time.perf_counter();[os.getppid() for _ in range(n)];print(round((time.perf_counter()-t)/n*1e9),'ns per call')"
done
```

Also run the CPU scaling part of the handoff script `sandbox-bench.py` (the part before the `herdr` loop) under each runtime. Proposed rule: switch only if Test 3 passes. Kata must also be at least 30% faster on the call test and on the scaling test at 8 workers. A Kata that only matches gVisor does not repay the added parts.

## What this note changes in earlier notes

- [podman-sandbox-runtimes](podman-sandbox-runtimes.md) step 5 says the `kvm` platform "is best on bare metal" and `/dev/kvm` exists "here". That host differs from the Debian VM here. On the Debian VM, `/dev/kvm` is absent. The note's sentence "Kata does not fit this host" was about a rootless Podman host. This note adds the Docker case.
- [agent-sandbox-build-capability](agent-sandbox-build-capability.md) records a BuildKit maintainer who says that Kata can run BuildKit. This note adds that a shared Unix socket between two Kata VMs is not expected to work.
- [agent-substrate](agent-substrate.md) says the microVM class needs `/dev/kvm`, and that cloud VMs need nested virtualization. This note agrees and adds the flags and costs.
- [microvm-workload-attestation-spire](microvm-workload-attestation-spire.md) did not read the `runtime-rs` docs and the Kata advisories. This note adds the `virtiofsd` advisories.

## Not tested

- No microVM ran. The host cannot run one. Every claim about Docker, Compose, `exec`, healthchecks and `--init` under Kata is an inference.
- I did not read the Kata Go runtime code for the cgroup of the VMM under Docker.
- I did not find a published benchmark of nested AMD virtualization, of Kata on Docker 29, or of current gVisor against a microVM.
- I did not check which cloud provider runs this VM. The AWS and Google Cloud flags are examples.
- The permission system denied `docker info`. I read `/etc/docker/daemon.json` and `runsc --version` only.
- Counts of QEMU CVEs are missing.

## Sources

- Kata Containers `4.4.0`: https://github.com/kata-containers/kata-containers/tree/4.4.0 (`docs/Limitations.md`, `docs/installation.md`, `docs/how-to/`, `docs/design/`, `versions.yaml`, `src/runtime/Makefile`, `src/runtime/config/`) and the advisories at https://github.com/kata-containers/kata-containers/security/advisories
- Kata issue 13484: https://github.com/kata-containers/kata-containers/issues/13484
- Firecracker `v1.18.0`: https://github.com/firecracker-microvm/firecracker/tree/v1.18.0 and https://github.com/firecracker-microvm/firecracker/security/advisories
- firecracker-containerd: https://github.com/firecracker-microvm/firecracker-containerd
- Cloud Hypervisor `v55.0`: https://github.com/cloud-hypervisor/cloud-hypervisor/tree/v55.0 and its security advisories
- gVisor: https://gvisor.dev/docs/architecture_guide/platforms/, https://gvisor.dev/docs/architecture_guide/performance/, https://gvisor.dev/docs/architecture_guide/security/, https://gvisor.dev/blog/2023/04/28/systrap-release/, https://gvisor.dev/blog/2023/06/27/directfs/
- NVD: https://nvd.nist.gov/vuln/detail/CVE-2026-95702, https://nvd.nist.gov/vuln/detail/CVE-2026-96812, https://nvd.nist.gov/vuln/detail/CVE-2025-2713
- QEMU: https://www.qemu.org/docs/master/system/security.html and `target/i386/cpu.c` at `v11.1.3`
- Linux KVM: https://docs.kernel.org/virt/kvm/x86/running-nested-guests.html
- Docker: https://docs.docker.com/engine/daemon/alternative-runtimes/, https://docs.docker.com/engine/storage/containerd/
- Google Cloud: https://docs.cloud.google.com/compute/docs/instances/nested-virtualization/overview
- AWS: https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/amazon-ec2-nested-virtualization.html
- Papers: https://pages.cs.wisc.edu/~swift/papers/vee20-isolation.pdf (VEE '20), https://www.usenix.org/system/files/nsdi20-paper-agache.pdf (NSDI '20), https://arxiv.org/abs/2110.11462 (Middleware '21), https://www.cs.columbia.edu/~nieh/pubs/asplos2020_dvh.pdf (ASPLOS '20)
- User report: https://github.com/carpenike/k8s-gitops/pull/6054
- This repo: `.devcontainer/compose.yaml`, `.devcontainer/README.md`, `.devcontainer/docs/networking.md`, `.devcontainer/docs/security-controls.md`, `docs/handoff/sandbox-lag-gvisor-2026-12-04.md`, branch `sandbox-cpus-8` at `e5fa22f`
