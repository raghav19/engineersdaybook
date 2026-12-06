# prmt or starship for a fast bash prompt on the host

Question: The bash prompt on the host is slower in this repo than in the home folder. Why? Is prmt faster than starship for this use?

Research date: 2026-12-06. Local repo state: branch `main` at `499128a`.

Versions read:

- prmt `v0.7.0` (release assets 2026-07-16). README, `Cargo.toml` and `src/modules/git.rs` on `master` at https://github.com/3axap4eHko/prmt. `master` can be ahead of the tag.
- starship `1.27.0`, git `2.47.3`, mise `2026.12.4` on the host.

Evidence tags:

- **[doc]**: the prmt README. A URL is given.
- **[src]**: prmt source on `master`. The file is given.
- **[measured]**: a command on the host on 2026-12-06. The host is a KVM VM with 16 CPUs, Debian kernel `6.12.38`, and ext4. The load average was about 12 (containerd, k3s, dockerd, gVisor sandboxes, k6).
- **[inference]**: a conclusion from the facts above.

## Answer

- The repo prompt is slow because the starship module `git_status` runs `git status` at each prompt. It adds about 40–70 ms. In the home folder there is no repo, so the module does nothing. [measured]
- prmt with the dirty marks is only a little faster than starship with its default config. prmt with the branch only is the fastest option by far. [measured]
- If you need the dirty marks, prmt saves about 25 ms for each prompt. If you can use the branch only, prmt saves about 80–100 ms. [inference]

## Why the prompt is slow on this host

- Each prompt runs `mise hook-env`, then `starship prompt`. `starship time` also runs after a command. [src] `starship init bash`, `mise activate bash` output.
- With the shell session state, `mise hook-env` takes 12–17 ms in both folders. mise is not the cause. [measured]
- A process start is slow and varies a lot. 50 starts of `/bin/true` gave min 0.9 ms, p50 7.7 ms, p90 45 ms. The CPUs were 85% idle. No cgroup throttled the user session. [measured]
- Disk access is fast: `stat` on the 1,118 tracked files took 34 ms. [measured]
- In the repo, `starship timings` showed `git_status` at 35–115 ms. The other modules took less than 10 ms each. [measured]

## prmt facts

- prmt renders a prompt from a format string. Example: `prmt --shell bash --code $? '{path} {git} {ok}{fail}'`. [doc]
- The default build reads git with gitoxide (`gix`) in its own process. It starts the `git` binary only as a fallback, when `gix` cannot open the repo or the status walk returns nothing. [src] `src/modules/git.rs`, `Cargo.toml`
- Git type `full` (the default) shows the branch and the marks `*` (modified), `+` (staged) and `?` (untracked). Type `short` (`{git::s}`) shows the branch only and does no status walk. The marks are fixed. There is no ahead/behind count and no stash mark. [src] `src/modules/git.rs`
- The README says "Starship averages 10-50ms". It gives no method, version or repo for this number. [doc]

## Measurements

Median of 25 runs of the prompt command, in ms. Two rounds. Script: `prmt-vs-starship.sh` in the session scratchpad. It ran each command and timed it with `date +%s%N`. [measured]

| Setup | Repo, round 1 | Repo, round 2 | Home, round 1 | Home, round 2 |
|---|---|---|---|---|
| starship, default config | 110 | 85 | 56 | 27 |
| starship, `git_status` off | 63 | 48 | 32 | 36 |
| prmt `{path} {git} {ok}{fail}` | 82 | 58 | 8 | 6 |
| prmt `{path} {git::s} {ok}{fail}` | 7 | 8 | 15 | 6 |

- prmt with `full` used 63 ms of kernel time for one run in the repo. `git status --porcelain=v1 --untracked-files=normal` used 19 ms. The `gix` status walk costs more kernel time than git on this host. [measured]
- `prmt --bench --code 0 '{git}'` in the repo: 100 runs, min 8.08 ms, avg 35.54 ms, max 252.12 ms. [measured]
- The starship default config runs many detection modules. The prmt format above has three modules. This is not a like-for-like test of the two tools. [inference]
