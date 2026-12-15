# sofka: a Rust Kubernetes TUI in place of k9s

Question: Can sofka replace k9s in the agent sandbox (`.devcontainer/`)? How do we install it with mise, how do we select a skin, and how much memory does the change save?
Research date: 2026-12-15. sofka `v0.44.1` (released 2026-12-09). k9s `0.60.0` in the sandbox image. This repo at `e07d975`.
Source: the GitHub repo `nklmilojevic/sofka`: `README.md`, `docs/configuration.md`, `docs/vs-k9s.md`, `docs/benchmark-k9s.md`, and the release API for `v0.44.1`.
Related: [agent-sandbox-memory-footprint](agent-sandbox-memory-footprint.md): a TUI uses RAM only while it runs. Image size does not set RAM use.

Evidence tags: [doc] the docs say it. [measured] I ran a read-only command in the sandbox. [inference] my own conclusion. UNVERIFIED: no source and no test.

## Answer

1. **sofka is a Kubernetes TUI in Rust, inspired by k9s.** It uses kube-rs and ratatui. The license is MIT or Apache-2.0. [doc] https://github.com/nklmilojevic/sofka
2. **mise has sofka in its registry.** `mise registry sofka` prints `aqua:nklmilojevic/sofka` in mise `2026.12.6`. [measured] Each release has Linux tarballs for `x86_64` and `aarch64`, gnu and musl, for example `sofka-v0.44.1-x86_64-unknown-linux-gnu.tar.gz`, plus `SHA256SUMS`. [doc] https://api.github.com/repos/nklmilojevic/sofka/releases/latest. I did not run the install in the sandbox. The image build is the check. UNVERIFIED.
3. **Bash completion:** `sofka completion bash`. [doc] `README.md`
4. **The skins of k9s are not necessary.** sofka has `catppuccin-mocha` and `tokyo-night` built in. With no `[skin] name`, it "auto-detects dark/light and picks catppuccin-mocha/-latte". `:skin <name>` changes the skin live. sofka has no env var for the skin, unlike `K9S_SKIN`. [doc] `docs/configuration.md`
5. **Config folder:** `$SOFKA_CONFIG_DIR`, else `$XDG_CONFIG_HOME/sofka`, else `~/.config/sofka`. `sofka import k9s` converts a k9s config. [doc] `docs/configuration.md`, `README.md`
6. **Disk saving: about 107 MiB.** The k9s `0.60.0` binary in the image is 139,391,136 bytes (133 MiB). [measured] The upstream sofka binary was 27,389,952 bytes (26 MiB) for `0.31.0` on macOS arm64. [doc] I did not measure the Linux binary of `v0.44.1`. [inference]
7. **RAM saving: about 414 MiB RSS, only while the TUI runs.** Upstream measured a median RSS of 324.41 MiB for sofka `0.31.0` and 738.23 MiB for k9s `0.51.0`, with 1441 pods, on an Apple M3 Max. [doc] `docs/benchmark-k9s.md`. The report says the results "do not establish a general performance advantage". The versions, the OS and the cluster are not those of the sandbox. [inference]
8. **Feature gaps are not listed.** Pulse (`:pulse`) and Xray (`:xray`) "do not work the same way as in k9s". [doc] `docs/vs-k9s.md`

## Facts

- Benchmark caveats: RSS includes shared resident pages. The benchmark took the RSS sample 5 seconds after the pod threshold, not at steady state. The builds were not matched: sofka used thin LTO and symbol removal, and k9s came from Nix. [doc] `docs/benchmark-k9s.md`
- sofka does Flux CD and Argo CD actions through the Kubernetes API, with no `flux` or `argocd` binary. [doc] `docs/vs-k9s.md`
- The node view shows requests as a share of allocatable capacity, with no Metrics Server. [doc] `docs/vs-k9s.md`
