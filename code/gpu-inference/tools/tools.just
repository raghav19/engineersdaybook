# The recipes that build and push one tool of tools/. Each tool folder imports this file.
#
# The justfile of each function imports it too (`import '../tools.just'`), so `just tools/<name>/push` works. The argument `tool` is the name of the
# function. It defaults to the folder that the justfile sits in.
#
# A function is a Python script built into one binary (interpreter and PyYAML inside) and pushed as its own artifact,
# <registry>/tools/<name>: an OCI image with one layer, the binary. Dependencies: pyproject.toml of the function, locked in its uv.lock.
#
#   just build [tool]  ty check the script (ruff runs in pre-commit), then the binary, built by uv from uv.lock -> out/tools/<name>/<name>.
#                      The folder out/tools/<name>/work-<key> has a file "built" when it succeeded: a second build with the same inputs is skipped.
#   just push [tool]   build, push once, then record its tag and digest in out/manifest.yaml (under `tools:`).
#                      A binary that the manifest already records is not pushed again.
#
# The identity of a function is the sha256 of its binary. The build is deterministic (fixed Python and hash seed, locked
# dependencies), so the same inputs give the same binary, on any checkout path, and the push (a fixed tar) the same digest.
# The tag is that sha256, known before the push, so there is one push and one tag.

set quiet
set fallback
set shell := ['bash', '-euo', 'pipefail', '-c']

# the root of the project (this file is tools/tools.just)
root := parent_directory(source_directory())
# the folder of the justfile: one tool of tools/
name := file_name(justfile_directory())
# the tag and digest of each pushed tool. Local only: CI writes them to the job summary
manifest := root / 'out' / 'manifest.yaml'
# build, push and the config recipe put the binaries here
tools := root / 'out' / 'tools'
# crane reads the login of `crane auth login ghcr.io`
registry := 'ghcr.io/raghav19/gpu-inference'

# the exact release, not 3.13: the interpreter is inside the binary, so another patch release is another binary
python := '3.13.15'
# PyInstaller flags; another set is another binary. No --clean: the cache of PyInstaller makes a second build fast, and the binary is the same without it
# --strip           remove the symbol table of libpython and of the compiled modules: nothing reads it at runtime (about 3 MiB less)
# --exclude-module  typer depends on rich, and rich on pygments and markdown_it, but no function uses them: each sets rich_markup_mode=None and
#                   pretty_exceptions_enable=False, so typer never imports rich (about 3 MiB less). A function that turns rich on fails at runtime
flags := '--onefile --noconfirm --log-level WARN --strip --exclude-module rich --exclude-module pygments --exclude-module markdown_it'

# PYTHONHASHSEED  Python gives strings a random hash on every start, which changes the order PyInstaller lists the modules in the bundle, so two
#                 builds of one source differ. A fixed seed gives one order. The value itself does not matter. It is set here, not for every recipe.
#
# key             PyInstaller notices an edit of the script, but not a new version of a dependency and not a new Python release: it keeps the old
#                 binary, or mixes the old and the new. So the work folder is named by a key of the Python release, the flags, the script, uv.lock and pyproject.toml.
#                 A change of one of them gives a new folder and a clean build. The same inputs give the same folder and a cached build.
#
# reads:  the script of the function, and its pyproject.toml and uv.lock
# writes: out/tools/<name>/<name>
# output: the binary, it runs without Python. On stderr: building, built, or up to date
# a build function: type-check the script with ty (pre-commit skips tools/), then build the binary from exactly what uv.lock says (--locked fails when pyproject.toml and uv.lock disagree)
[script('bash')]
build tool=name:
    set -euo pipefail
    export PYTHONHASHSEED=1
    cd {{ root }}/tools/{{ tool }}
    script={{ replace(tool, '-', '_') }}.py
    key=$(cat <(printf '%s %s' "{{ python }}" "{{ flags }}") uv.lock pyproject.toml "$script" | sha256sum | cut -c1-10)
    work={{ tools }}/{{ tool }}/work-$key
    mkdir -p {{ tools }}/{{ tool }}
    find {{ tools }}/{{ tool }} -maxdepth 1 -name 'work*' ! -path "$work" -exec rm -rf {} +
    # work/built: same inputs, same binary. stderr: the pipeline puts the stdout of a recipe in the pull request report
    if [ -f "$work/built" ] && [ -x {{ tools }}/{{ tool }}/{{ tool }} ]; then echo "{{ tool }} is up to date" >&2; exit 0; fi
    echo "building {{ tool }} ..." >&2
    uv=(uv run --quiet --locked --python {{ python }} --project "$PWD" --group build)
    "${uv[@]}" ty check --quiet "$script"
    "${uv[@]}" pyinstaller {{ flags }} \
      --name {{ tool }} \
      --distpath {{ tools }}/{{ tool }} \
      --workpath "$work" \
      --specpath "$work" \
      "$script"
    touch "$work/built"
    echo "built {{ tool }} in ${SECONDS}s" >&2

# reads:  out/tools/<name>/<name>, and out/manifest.yaml
# writes: the registry, <registry>/tools/<name>:sha256-<sha256 of the binary>
# writes: out/manifest.yaml: `tools: <name>: {tag, digest}`. The file is created when it is not there
# output: nothing when the manifest already records this binary: the tag is its sha256, so the same binary is the same tag
# a build function: build it, push the binary once and record it
[script('bash')]
push tool=name: (build tool)
    set -euo pipefail
    binary={{ tools }}/{{ tool }}/{{ tool }}
    sha=$(sha256sum "$binary" | cut -d' ' -f1)
    tag=sha256-$sha
    if [ -f {{ manifest }} ] && [ "$(N={{ tool }} yq '.tools[strenv(N)].tag // ""' {{ manifest }})" = "$tag" ]; then exit 0; fi
    # A fixed tar: no time, no owner. The same binary gives the same layer.
    layer={{ tools }}/{{ tool }}/layer.tar.gz
    tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -C {{ tools }}/{{ tool }} -cf - {{ tool }} | gzip -n > "$layer"
    # Append to an empty base: an OCI image with one layer.
    crane append --oci-empty-base -f "$layer" -t {{ registry }}/tools/{{ tool }}:$tag >/dev/null
    digest=$(crane digest {{ registry }}/tools/{{ tool }}:$tag)
    touch {{ manifest }}
    N={{ tool }} TAG=$tag DIGEST=$digest \
      yq -i '.tools[strenv(N)] = {"tag": strenv(TAG), "digest": strenv(DIGEST)}' {{ manifest }}
    echo "{{ tool }}: $tag $digest"
