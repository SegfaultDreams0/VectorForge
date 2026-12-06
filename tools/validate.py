#!/usr/bin/env python3
"""Validate the VectorForge module tree.

Checks module counts, duplicate names, duplicate normalized bodies,
static require resolution against the Rojo project tree, an optional
Luau compile pass, and the core regression cases.
"""

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
from collections import Counter, defaultdict

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import regression_bundle

EXPECTED_MODULES = 346
SOURCE_EXTENSIONS = (".lua", ".luau")


def pascal_case(name):
    return "".join(part.capitalize() for part in name.split("-"))


def load_project_tree(root):
    with open(os.path.join(root, "default.project.json"), encoding="utf-8") as handle:
        project = json.load(handle)
    replicated = project["tree"]["ReplicatedStorage"]
    tree = {}
    modules = []

    def add_path(node, path):
        for entry in sorted(os.listdir(path)):
            full = os.path.join(path, entry)
            if os.path.isdir(full):
                child = {}
                node[entry] = child
                add_path(child, full)
            elif entry.endswith(SOURCE_EXTENSIONS):
                stem = os.path.splitext(entry)[0]
                node[stem] = full
                modules.append(full)

    def walk(node, spec):
        for name, child in spec.items():
            if name.startswith("$"):
                continue
            if isinstance(child, dict) and "$path" in child:
                subtree = {}
                node[name] = subtree
                add_path(subtree, os.path.join(root, child["$path"]))
            elif isinstance(child, dict):
                subtree = {}
                node[name] = subtree
                walk(subtree, child)

    walk(tree, replicated)
    return tree, modules


def normalized_body(text):
    text = re.sub(r"--\[\[.*?\]\]", "", text, flags=re.S)
    text = re.sub(r"--[^\n]*", "", text)
    return re.sub(r"\s+", "", text)


def find_duplicates(modules):
    names = Counter(os.path.splitext(os.path.basename(path))[0] for path in modules)
    duplicate_names = {name: count for name, count in names.items() if count > 1}
    bodies = defaultdict(list)
    for path in modules:
        with open(path, encoding="utf-8", errors="replace") as handle:
            digest = hashlib.sha256(normalized_body(handle.read()).encode()).hexdigest()
        bodies[digest].append(path)
    duplicate_bodies = [paths for paths in bodies.values() if len(paths) > 1]
    return duplicate_names, duplicate_bodies


def module_location(tree, path):
    def search(node, prefix):
        for name, child in node.items():
            if child == path:
                return prefix
            if isinstance(child, dict):
                found = search(child, prefix + [name])
                if found is not None:
                    return found
        return None

    return search(tree, [])


CHAIN = re.compile(
    r'(game:GetService\("ReplicatedStorage"\)|[A-Za-z_][\w.]*?)'
    r'((?::WaitForChild\("[^"]+"\))+)'
)
SEGMENT = re.compile(r':WaitForChild\("([^"]+)"\)')
ASSIGNMENT = re.compile(r"local\s+([A-Za-z_]\w*)\s*=\s*([^\n;]+)")


def resolve_chain(tree, base, segments):
    node = tree
    for name in base:
        if not isinstance(node, dict) or name not in node:
            return None
        node = node[name]
    for segment in segments:
        if not isinstance(node, dict) or segment not in node:
            return None
        node = node[segment]
    return base + segments


def check_requires(tree, modules, root):
    resolved = 0
    unresolved = []
    for path in modules:
        with open(path, encoding="utf-8", errors="replace") as handle:
            text = handle.read()
        location = module_location(tree, path) or []
        aliases = {"ReplicatedStorage": []}
        for name, rhs in ASSIGNMENT.findall(text):
            match = CHAIN.search(rhs)
            if match:
                anchor = match.group(1)
                segments = SEGMENT.findall(match.group(2))
                if anchor.startswith("game:GetService"):
                    base = []
                elif anchor == "script.Parent":
                    base = location
                elif anchor in aliases:
                    base = aliases[anchor]
                else:
                    continue
                target = resolve_chain(tree, base, segments)
                if target is not None:
                    aliases[name] = target
        for match in CHAIN.finditer(text):
            anchor = match.group(1)
            segments = SEGMENT.findall(match.group(2))
            if anchor.startswith("game:GetService"):
                base = []
            elif anchor == "script.Parent":
                base = location
            elif anchor in aliases:
                base = aliases[anchor]
            else:
                continue
            if resolve_chain(tree, base, segments) is None:
                chain = anchor + "".join(':WaitForChild("%s")' % s for s in segments)
                unresolved.append((os.path.relpath(path, root), chain))
            else:
                resolved += 1
    return resolved, unresolved


def compile_modules(modules, compiler):
    failures = []
    for path in modules:
        result = subprocess.run(
            [compiler, path], capture_output=True, text=True, timeout=120
        )
        if result.returncode != 0:
            detail = (result.stderr or result.stdout).strip().splitlines()
            failures.append((path, detail[0] if detail else "compile failed"))
    return failures


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", default=os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    parser.add_argument("--luau-compile", dest="luau_compile", default=None)
    args = parser.parse_args()

    tree, modules = load_project_tree(args.root)
    counts = Counter()
    for path in modules:
        location = module_location(tree, path) or []
        counts[location[0] if location else "?"] += 1

    print("Modules: %d (expected %d)" % (len(modules), EXPECTED_MODULES))
    for name in sorted(counts):
        print("  %s: %d" % (name, counts[name]))

    failed = False
    duplicate_names, duplicate_bodies = find_duplicates(modules)
    print("Duplicate module names: %d" % len(duplicate_names))
    for name, count in sorted(duplicate_names.items()):
        print("  %s x%d" % (name, count))
        failed = True
    print("Duplicate normalized bodies: %d" % len(duplicate_bodies))
    for paths in duplicate_bodies:
        for path in paths:
            print("  %s" % os.path.relpath(path, args.root))
        failed = True

    resolved, unresolved = check_requires(tree, modules, args.root)
    print("Require chains resolved: %d" % resolved)
    print("Require chains unresolved: %d" % len(unresolved))
    for path, chain in unresolved:
        print("  %s: %s" % (path, chain))
        failed = True

    if args.luau_compile:
        failures = compile_modules(modules, args.luau_compile)
        print("Compile pass: %d/%d" % (len(modules) - len(failures), len(modules)))
        for path, detail in failures:
            print("  %s: %s" % (os.path.relpath(path, args.root), detail))
            failed = True
    else:
        print("Compile pass: skipped (no --luau-compile given)")

    if args.luau_compile:
        compiler_dir = os.path.dirname(os.path.abspath(args.luau_compile))
        luau_binary = os.path.join(compiler_dir, "luau.exe" if args.luau_compile.endswith(".exe") else "luau")
        if os.path.isfile(luau_binary):
            code, output = regression_bundle.run_regressions(args.root, luau_binary)
            print("Core regressions:")
            for line in output.splitlines():
                print("  %s" % line)
            if code != 0:
                failed = True
        else:
            print("Core regressions: skipped (luau binary not found next to the compiler)")
    else:
        print("Core regressions: skipped (no --luau-compile given)")

    if failed:
        print("Validation failed")
        return 1
    print("Validation passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
