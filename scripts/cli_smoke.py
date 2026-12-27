"""Integration tests against the actual compiled executable, not mocks."""
import json
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent.parent
CLI = ROOT / "_build/js/debug/build/cmd/main/main.js"
def invoke(*args):
    return subprocess.run(["node", str(CLI), *map(str, args)], cwd=ROOT,
                          text=True, capture_output=True, timeout=10)
def case(expected, *args):
    p = invoke(*args)
    assert p.returncode == expected, (args, p.returncode, p.stdout, p.stderr)
    return p
def report(code, filename):
    p = case(code, "--json", ROOT/"fixtures"/filename)
    assert not p.stderr, p.stderr
    result = json.loads(p.stdout)
    assert result["schema_version"] == 1
    assert result["kind"] == "power-report"
    assert result["has_issues"] == (code == 1)
    return result

healthy = report(0, "healthy-source.dtb")
assert len(healthy["nodes"]) == 3 and len(healthy["edges"]) == 2
assert not healthy["graph"]["disabled_impact"]
disabled = report(1, "disabled-source.dtb")
assert set(disabled["graph"]["disabled_impact"]) == {"/regulator", "/example-load"}
cycle = report(1, "dependency-cycle.dtb")
assert set(cycle["graph"]["cycle_members"]) == {"/a","/b"}
assert cycle["graph"]["cycle_blocked"] == ["/load"]
dangling = report(1, "dangling-supply.dtb")
assert dangling["findings"] == [{"path":"/load","property":"vdd-supply","code":"unresolved-supply-phandle"}]

forward = json.loads(case(1,"--diff","fixtures/healthy-source.dtb","fixtures/disabled-source.dtb").stdout)
assert forward["has_regressions"] is True
assert set(forward["newly_disabled_impacts"]) == {"/regulator","/example-load"}
back = json.loads(case(0,"--diff","fixtures/disabled-source.dtb","fixtures/healthy-source.dtb").stdout)
assert back["has_regressions"] is False
assert set(back["recovered_impacts"]) == {"/regulator","/example-load"}
same = json.loads(case(0,"--diff","fixtures/dependency-cycle.dtb","fixtures/dependency-cycle.dtb").stdout)
assert same["has_regressions"] is False
dot = case(1,"--dot","fixtures/disabled-source.dtb").stdout
assert '"/source" -> "/regulator" [label="vin-supply"];' in dot

with tempfile.TemporaryDirectory() as d:
    root = Path(d)
    bad = root/"bad.dtb"; bad.write_bytes(b"not a DTB")
    large = root/"large.dtb"
    with large.open("wb") as f: f.truncate(16 * 1024 * 1024 + 1)
    for path in (bad,large,root,root/"missing.dtb"):
        p=case(2,"--json", path)
        assert not p.stdout and p.stderr
    assert "Usage:" in case(0,"--help").stdout
    assert "Usage:" in case(2,"--unknown").stderr

print("CLI integration PASS: 4 actual DTB fixtures; forward/reverse/no-op diff; DOT; malformed/oversized/directory/missing inputs; flags")
