# Handoff: typing lag in the Herdr terminal, and the gVisor tests (2026-12-04)

A record of one session. It can be out of date. Check each number on your host before you rely on it.

## Goal of the owner

Typing and pane switching lag in Herdr when many panes are open. The host has much free CPU and memory. The owner wants to find the cause, test gVisor settings on the host, and open a PR for the best setting.

## Where the work stands

| Item | State |
|---|---|
| Cause of the lag | Not found. Two leads below. |
| Herdr setting that removes the lag | None. The Herdr 0.9.5 docs have no such key. |
| PR #505 (tool pins) | Merged. `resvg` stays at 0.49. |
| PR #506 (direct chords for pane, tab and agent switching) | Open. It adds shortcuts. It does not fix the lag. |
| gVisor tests on the host | Not started. This document has the plan. |

## The setup, from the repo files

- The agent runs under the gVisor runtime `runsc-uds`, in the service `agent` of `.devcontainer/compose.yaml`.
- That service has `cpus: 4`, `mem_limit: 6g` and `pids_limit: 2048`.
- You install the runtime once on the host with `runsc install`. The README step is `.devcontainer/README.md`, section "Prerequisites", step 4.
- The host terminal is Ghostty on Omarchy. Herdr is 0.9.5 and runs in the container.
- The sandbox shows the kernel `Linux 4.19.0-gvisor`, 4 CPUs and 6 GB of memory.

## The numbers

All numbers come from inside the sandbox, except the `docker stats` table. The owner took that table on the host.

### Valid

`docker stats` on the host (one snapshot, no typing at that moment):

| Container | CPU | Memory | PIDs |
|---|---|---|---|
| `sandbox-agent-1` | 28.53% | 1.344 GiB of 6 GiB | 333 |
| `sandbox-builder-1` | 2.44% | 69.73 MiB of 2 GiB | 46 |
| `sandbox-proxy-1` | 0.01% | 45.38 MiB of 256 MiB | 19 |

The owner also saw about 200% CPU in `docker stats` while typing.

CPU sampler: 48 samples of 5 seconds in the sandbox, while the owner typed. The values are percent of one core, summed over the processes inside the sandbox.

- The median total was 79%. The peaks were 253%, 225%, 217% and 214%.
- Each peak came from one `claude` process. One `claude` process used up to 163% of a core.
- In the busy samples, the `herdr server` process used 30% to 46%, and the `herdr` client used 15% to 30%.
- Five `claude` processes were running, one for each workspace.

CPU scaling: N busy Python workers for 4 seconds each. The sandbox was clean. The value is the total work compared with one worker.

| Workers | 2 | 3 | 4 | 6 | 8 |
|---|---|---|---|---|---|
| Total work | 1.99x | 2.92x | 3.04x | 2.52x | 3.07x |

The sandbox has 4 CPUs, but the total work stops at about 3x. The cause is not tested.

Herdr response: the time of `herdr pane list`, with N busy processes. The time includes the start of the CLI. Use it to compare, not as an absolute value.

| Busy processes | 0 | 2 | 4 | 6 |
|---|---|---|---|---|
| p50 | 48 ms | 56 ms | 80 ms | 181 ms |
| p95 | 145 ms | 167 ms | 123 ms | 321 ms |
| max | 204 ms | 170 ms | 200 ms | 802 ms |

Herdr stays quick up to 4 busy processes. At 6 busy processes, the median is about 4 times slower.

Memory: used memory in the sandbox was 2.3 to 2.5 GB, with 3.6 GB or more available. Six extra panes (3 CPU loops, 3 output floods) added about 160 MB. The `free -m` value is higher than the `docker stats` value. The two tools count cache in a different way.

### Discarded

- The first burner test and the first pane test. My script killed the `timeout` wrapper and not the `sh` loop. 12 busy loops ran for about 7 minutes and skewed both tests.
- The idle value of 98 ms and the load values of 589 ms, 1187 ms and 4014 ms came from those runs. Do not use them.
- The 4 subagents each ran a 35-second loop. The elapsed times (36 to 37 seconds) only show that the timer worked. They do not measure speed.

## What the Herdr docs say

Source: the Herdr 0.9.5 config reference and the troubleshooting page, read on 2026-12-04.

- The config has no key for frame rate, threads, input latency or CPU use.
- The nearest key is `advanced.scrollback_limit_bytes`. The default is 10 MB for each pane. It limits memory and is not a lag setting.
- The Keyboard page lists vetted `ctrl+alt` chords for direct switching. PR #506 uses them.
- `herdr config check` reads a config file and prints its errors. `HERDR_CONFIG_PATH` selects the file.

## Leads, not proven

1. **The gVisor cost.** Each terminal read and write goes through the gVisor kernel. The total work stops at about 3x on 4 CPUs. The `docker stats` value of 200% can include the work of gVisor itself.
2. **Many active agents.** A `claude` process can use more than one core in a burst. Four or more busy processes at once slow Herdr.

The CPU limit is not the cause. At the owner's snapshot the sandbox used 28% of the limit of 400%.

## gVisor options to test

The agent did not read the gVisor docs. The list below comes from memory. Check each option on https://gvisor.dev/docs/ first. The host must approve `gvisor.dev` for the agent, if the agent does the research (see `docs/agents/sandbox-network.md`).

- **The platform.** `runsc` has a `--platform` flag. The values are `systrap`, `ptrace` and `kvm`. The `kvm` platform needs `/dev/kvm` on the host. It can lower the cost of each system call. It is not verified here.
- **The CPU limit.** Raise `cpus` in `compose.yaml` from 4 to 6. If the scaling table then reaches about 5x, the limit matters. If it stays at 3x, it does not.

## Test plan on the host

Run the steps in order. Write each result in a table like the one above.

1. Record the setup:
   `nproc`, `lscpu | head -20`, `runsc --version`, `cat /etc/docker/daemon.json`, `ls -l /dev/kvm`, `systemd-detect-virt`.
   Find the platform of the running sandbox: `ps -eo args | grep '[r]unsc' | head -3`.
2. Baseline: run the script in the last section inside the sandbox. Run it with the 5 usual panes open, and with no pane busy.
3. Variant A, `kvm` platform. Install a second runtime next to `runsc-uds`. The syntax follows the README: `sudo runsc install --runtime=runsc-kvm -- --host-uds=open --platform=kvm`. Then run `sudo systemctl restart docker`. Edit `runtime:` of the service `agent` in `compose.yaml`, and run `just sandbox-restart`. Run the script again.
4. Variant B, 6 CPUs. Set `cpus: 6`, restart, and run the script again.
5. Type in a pane while `docker stats` runs, for each variant. Note whether the lag drops. The script cannot measure typing. Only you can feel it.

Decision rule: take a variant when all three tests pass. The scaling is at least 3.5x at 4 workers. The Herdr p50 at 6 busy processes is under 100 ms. The typing feels better.

## What the PR needs

- The runtime change: the `runtime:` line of the service `agent` in `.devcontainer/compose.yaml`, and the install step in `.devcontainer/README.md` (Prerequisites, step 4).
- A `cpus` change, only if variant B won.
- The numbers of the winning variant in the PR body, in the format of the tables above.
- A note in the README about the host need (`/dev/kvm`), if variant A won.
- `compose.yaml` is outside `agent/`. A change there needs `just sandbox-restart` and no image build.

## Traps

- Do not kill a `timeout` wrapper to stop a loop. The loop keeps running as an orphan. Use a loop with its own time limit, or kill the process group.
- Do not run a test while another test runs. Check first: `ps -eo args | grep -c '[w]hile :'` must print `0`.
- The sampler and the scripts run inside the sandbox. They do not see the work of the gVisor kernel on the host.
- Raising `mem_limit` is not safe. The README assumes 8.5 GB of free host memory for all services.

## Not checked

- The cause of the plateau at 3x.
- Every gVisor option in the list above.
- The typing lag itself. I measured the response of `herdr pane list`, not keystrokes.
- The effect of PR #506 on the feel of switching.

## Script

Save it as `sandbox-bench.py` in a folder that allows execution. Run `python3 sandbox-bench.py` inside the sandbox, in a pane of Herdr. It takes about 1.5 minutes. Every worker stops by itself.

```python
import multiprocessing as mp, time, os, subprocess, statistics as st

def work(q, secs):
    n = 0
    end = time.perf_counter() + secs
    while time.perf_counter() < end:
        for _ in range(20000):
            pass
        n += 1
    q.put(n)

def run(workers, secs=4):
    q = mp.Queue()
    ps = [mp.Process(target=work, args=(q, secs)) for _ in range(workers)]
    [p.start() for p in ps]
    [p.join() for p in ps]
    return sum(q.get() for _ in ps)

def burn(secs):
    end = time.perf_counter() + secs
    while time.perf_counter() < end:
        pass

def pct(v, p):
    v = sorted(v)
    return v[min(len(v) - 1, int(len(v) * p))]

base = run(1)
print(f"nproc={os.cpu_count()}  1 worker = {base} units (=1.00x)")
for n in (2, 3, 4, 6, 8):
    print(f"{n} workers: total {run(n) / base:.2f}x of one core")

for n in (0, 2, 4, 6):
    ps = [mp.Process(target=burn, args=(16,)) for _ in range(n)]
    [p.start() for p in ps]
    time.sleep(2)
    rtt = []
    end = time.time() + 10
    while time.time() < end:
        t = time.perf_counter()
        subprocess.run(["herdr", "pane", "list"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        rtt.append((time.perf_counter() - t) * 1000)
        time.sleep(0.2)
    [p.join() for p in ps]
    print(f"burners={n}: herdr_rtt_ms p50={st.median(rtt):.0f} p95={pct(rtt, .95):.0f} max={max(rtt):.0f} (n={len(rtt)})")
```
