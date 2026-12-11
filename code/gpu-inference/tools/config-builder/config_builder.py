"""config-builder: merge the config levels of one region into one values file (ADR 0015).

usage: config-builder <config dir> <cluster.yaml> <output file>

Input   the levels of config/ named by `placement` in <cluster.yaml>, top to bottom; every *.yaml of a level is read:

            placement: regions/us-east-1   ->   config/*.yaml                     global, the same in every region
                                                config/regions/*.yaml
                                                config/regions/us-east-1/*.yaml

Output  <output file>: one `name: value` per line, each with the file it came from.
        `just config` converts it to config.json, and each Terraform component reads that with -var-file.

Rules   - a lower level wins over a level above it, and says so
        - the same name twice in ONE level is an error: there is no winner
        - a value is plain (`name: value`) or a map of plain values (`tags: {Project: x}`), never a list
        - a lower level replaces a whole map: the keys of two levels do not merge
        - a name that no setters.yaml lists is an error: nothing would use it (a misspelt override)
"""

import argparse
import sys
from pathlib import Path

import yaml


def placement_folders(config_dir: Path, placement: str) -> list[Path]:
    """Return the folders to read, top down: config/, then config/regions/, config/regions/us-east-1/ along the placement."""
    folders = [config_dir]
    for part in placement.split("/"):
        folders.append(folders[-1] / part)
    return folders


def display_path(file: Path, root: Path) -> Path:
    """Return a file as messages show it: relative to the folder that holds config/."""
    return file.relative_to(root)


def merge_file(file: Path, set_here: dict[str, Path], config: dict[str, object], source: dict[str, Path], root: Path) -> None:
    """Merge the names of one file into config. Overwrite a name set before, and print that."""
    for name, value in (yaml.safe_load(file.read_text()) or {}).items():
        if isinstance(value, list) or (isinstance(value, dict) and any(isinstance(v, (dict, list)) for v in value.values())):
            sys.exit(
                f"{display_path(file, root)}: {name} is not a plain value or a map of plain values (name: value, name: {{key: value}})"
            )
        if name in set_here:
            sys.exit(f"{name} is set in both {display_path(set_here[name], root)} and {display_path(file, root)}: same level, no winner")
        if name in source:
            print(f"  {name}: {display_path(source[name], root)} -> {display_path(file, root)}")
        set_here[name] = source[name] = file
        config[name] = value


def merge_level(folder: Path, config: dict[str, object], source: dict[str, Path], root: Path) -> None:
    """Merge every *.yaml of one level, in name order."""
    set_here: dict[str, Path] = {}  # name -> file, for this level only: two files of one level must not set one name
    for file in sorted(folder.glob("*.yaml")):
        print(f"config: {display_path(file, root)}")
        merge_file(file, set_here, config, source, root)


def collect_setter_names(root: Path) -> set[str]:
    """Return every name that some setters.yaml lists."""
    known: set[str] = set()
    for file in root.rglob("setters.yaml"):
        known |= set(yaml.safe_load(file.read_text()) or {})
    return known


def reject_unknown_names(config: dict[str, object], source: dict[str, Path], known: set[str], root: Path) -> None:
    """Exit on a name that no setters.yaml lists: nothing would use it (a misspelt override)."""
    for name in config:
        if name not in known:
            sys.exit(f"{display_path(source[name], root)}: {name} is not in any setters.yaml, so nothing would use it (misspelt?)")


def write_values_file(config: dict[str, object], source: dict[str, Path], output_file: Path, root: Path) -> None:
    """Write one line per name, the file it came from as a trailing comment. A map stays on its line (flow style)."""
    output_file.parent.mkdir(parents=True, exist_ok=True)
    with output_file.open("w") as out:
        for name, value in config.items():
            out.write(
                f"{yaml.safe_dump({name: value}, default_flow_style=None if isinstance(value, dict) else False).rstrip()}  # {display_path(source[name], root)}\n"
            )


def main() -> None:
    parser = argparse.ArgumentParser(prog="config-builder", description="Merge the config levels of one region into one values file.")
    parser.add_argument("config_dir", type=Path)
    parser.add_argument("cluster_file", type=Path)
    parser.add_argument("output_file", type=Path)
    args = parser.parse_args()

    root = args.config_dir.parent
    placement = yaml.safe_load(args.cluster_file.read_text())["placement"]

    config: dict[str, object] = {}  # the result: name -> value, a lower level overwrites
    source: dict[str, Path] = {}  # name -> the file that set the value now in config
    for folder in placement_folders(args.config_dir, placement):
        merge_level(folder, config, source, root)

    reject_unknown_names(config, source, collect_setter_names(root), root)
    write_values_file(config, source, args.output_file, root)


if __name__ == "__main__":
    main()
