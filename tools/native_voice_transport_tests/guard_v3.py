#!/usr/bin/env python3
"""Offline, version-bound audit. A failed legacy assertion always leaves this command nonzero."""
import ast
from collections import Counter
from contextlib import redirect_stdout
import hashlib
import io
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
LEGACY = Path(__file__).with_name("guard.py").resolve()
GUARD_SHA256 = "3942409037e212f5d4aee12c053c04de8fe1c68df845c833d32ab4324a312844"
BASE = "92d357ab754aebed52eb76d61d03c6c75467f9cb"
FROZEN = "93743f944128846cfaebf54794279e7df0512225"
SCOPE = ("apps", "brain", "shared-protocol")


def git(*args):
    return subprocess.check_output(["git", "-C", str(ROOT), *args])


def require(condition, message):
    if not condition:
        raise SystemExit("v3 integrity failure: " + message)


class Census(ast.NodeTransformer):
    """Evaluate each original predicate once, including loops; never emit legacy success banners."""

    def visit_Assert(self, node):
        label = node.msg if node.msg is not None else ast.Constant(None)
        entry = ast.Expr(ast.Call(ast.Name("record", ast.Load()), [
            ast.Constant(node.lineno), node.test, label
        ], []))
        return ast.copy_location(entry, node)


def callback_calls():
    graph = {}
    for unit in ("NativeVoiceRing.c", "NativeVoiceRealtime.c"):
        source = ROOT / "apps/macos/NativeVoiceTransport" / unit
        ir = subprocess.check_output([
            "xcrun", "clang", "-std=c11", "-O0", "-S", "-emit-llvm", "-mmacosx-version-min=26.5",
            "-DNATIVE_VOICE_DIRECT_VPIO=1", "-DNATIVE_VOICE_SAME_FRAME_DIAGNOSTICS=1",
            str(source), "-o", "-"
        ], text=True)
        for name, body in re.findall(r"^define [^\n]*?@(\w+)\([^\n]*\{\n(.*?)^}", ir, re.M | re.S):
            require(name not in graph, "ambiguous C symbol " + name)
            graph[name] = set()
            for line in body.splitlines():
                if not re.search(r"\b(call|invoke|callbr)\b", line):
                    continue
                direct = re.search(r"\bcall\b[^@]*@([\w.]+)\(", line)
                require(direct, "unresolved call in " + name)
                graph[name].add(direct[1])
    return graph


def external_calls(graph):
    roots = {"nvt_direct_vpio_capture", "nvt_direct_vpio_render", "nvt_split_vpio_silence",
             "nvt_direct_vpio_changed", "nvt_rt_capture", "nvt_rt_render_at_time", "nvt_rt_render"}
    require(roots <= graph.keys(), "missing C callback roots")
    reached = set()
    pending = list(roots)
    while pending:
        fn = pending.pop()
        if fn not in reached:
            reached.add(fn)
            pending.extend(graph.get(fn, ()))
    require({"write_frames", "read_frames", "offer_same_frame"} <= reached, "incomplete callback graph")
    return reached - graph.keys()


def audit(legacy, ref):
    code = legacy.read_bytes()
    require(hashlib.sha256(code).hexdigest() == GUARD_SHA256, "legacy guard hash")
    require(not sys.flags.optimize, "requires assertions")
    require(not git("diff", "--name-only", ref, "--", *SCOPE), "frozen source drift")
    require(not git("diff", "--cached", "--name-only", ref, "--", *SCOPE), "index drift")
    require(not git("ls-files", "--others", "--exclude-standard", "--", *SCOPE), "untracked source")
    print("apps_tree", git("rev-parse", ref + ":apps").decode().strip())
    result = subprocess.run([sys.executable, str(legacy)], cwd=legacy.parents[2], capture_output=True, text=True)
    print("legacy_exit", result.returncode)
    if result.returncode:
        require("AssertionError" in result.stderr, "legacy execution error")
        print("legacy_first_failure_line", re.findall(r"guard\.py\", line (\d+)", result.stderr)[-1])

    visits, failures = Counter(), Counter()
    details = {}

    def record(line, ok, label):
        visits[line] += 1
        if not ok:
            failures[line] += 1
            if label is not None:
                details.setdefault(line, set()).update(label if isinstance(label, set) else [label])

    tree = ast.parse(code)
    lines = {n.lineno for n in ast.walk(tree) if isinstance(n, ast.Assert)}
    instrumented = ast.fix_missing_locations(Census().visit(tree))
    scope = {"__file__": str(legacy), "record": record}
    with redirect_stdout(io.StringIO()):
        exec(compile(instrumented, str(legacy), "exec"), scope)
    require(lines == set(visits), "unvisited assertions " + str(sorted(lines - set(visits))))
    print("assertion_sites", len(lines), "evaluations", sum(visits.values()), "failed", sum(failures.values()))
    print("all_pass_sites", *sorted(lines - failures.keys()))
    for line in sorted(failures):
        print("failed_site", line, failures[line], "/", visits[line], *sorted(details.get(line, ())))

    permitted = scope["evidence_permitted"]
    baseline = set(git("diff", "--name-only", scope["P4_SOURCE"], BASE, "--", *SCOPE).decode().splitlines()) - permitted
    current = scope["evidence_changes"] - permitted
    print("baseline_excess", len(baseline), "candidate_excess", len(current))
    print("added", *sorted(current - baseline))
    print("removed", *sorted(baseline - current))
    if ref == FROZEN:
        project = (ROOT / scope["project"]).read_text()
        require("APPLE_VP_QWEN38_LAB" not in project, "joint mode in project defaults")
        graph = callback_calls()
        calls = external_calls(graph)
        allowed = {"AudioUnitRender", "llvm.memcpy.p0.p0.i64", "llvm.memset.p0.i64",
                   "llvm.fabs.f32", "llvm.fabs.f64"}
        require("AudioUnitRender" in calls and calls <= allowed, "review external calls " + str(calls))
        print("callback_external_calls", *sorted(calls))
        graph["offer_same_frame"].add("calloc")
        require("calloc" in external_calls(graph) - allowed, "allocation negative control")
        print("synthetic_allocation_detected=1")
    return int(bool(failures or result.returncode))


if __name__ == "__main__":
    if sys.argv[1:] == ["--baseline"]:
        # Materialize only tracked sources in a disposable directory. Never change the user's index.
        with tempfile.TemporaryDirectory() as directory:
            path = LEGACY.relative_to(ROOT)
            tracked = git("ls-tree", "-d", "--name-only", BASE, "--", *SCOPE).decode().splitlines()
            archive = git("archive", BASE, "--", *tracked, str(path))
            subprocess.run(["tar", "-xf", "-", "-C", directory], input=archive, check=True)
            os.environ.update(GIT_DIR=git("rev-parse", "--absolute-git-dir").decode().strip(),
                              GIT_WORK_TREE=directory, GIT_INDEX_FILE=str(Path(directory) / "index"))
            git("read-tree", BASE)
            sys.exit(audit(Path(directory).resolve() / path, BASE))
    require(not sys.argv[1:], "use --baseline or no arguments")
    sys.exit(audit(LEGACY, FROZEN))
