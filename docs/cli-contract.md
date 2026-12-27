# CLI contract (schema version 1)

Input: a read-only DTB file, at most 16 MiB, decoded with pinned MoonFDT.
No device control, file rewriting, generated overlays, or live hardware probing.

| Mode | stdout | Exit 0 | Exit 1 | Exit 2 |
|---|---|---|---|---|
| INPUT | human-readable report | no covered issue | issue | I/O/format/usage error |
| --json INPUT | JSON power-report | no covered issue | issue | error, stdout empty |
| --dot INPUT | DOT graph | no covered issue | issue | error, stdout empty |
| --diff BASE CANDIDATE | JSON power-diff | no **new** risk | newly detected risk | error, stdout empty |

Diagnostics are limited to the documented rules, not comprehensive Linux checking.
An unresolved supply may omit an edge, so topology layers are only derived from known edges.
A graph layer does not equal measured power-on sequencing. Standalone disabled rails without enabled consumers are not automatically errors.

## Power report
- schema_version: number 1; kind: power-report.
- has_issues: boolean; nodes: path/boolean enabled records; edges: provider, consumer, property.
- findings: path/property/code records.
- graph: layers; cycle_members; cycle_blocked; disabled_impact; missing_endpoints; duplicate_paths.
Paths are full tree paths; order follows MoonBit's deterministic string comparison.
DOT colors: red=cycle, gray dashed=disabled, orange=affected enabled consumer, purple=cycle-blocked; multiple conditions use priority cycle→disabled→affected→blocked. JSON retains all conditions.

## Power diff
- schema_version: number 1; kind: power-diff; has_regressions: boolean.
- added_edges, removed_edges, added_nodes, removed_nodes, status_changes (after-state records).
- added_findings, resolved_findings; newly_disabled_impacts, recovered_impacts.
- newly_cyclic_nodes, newly_cycle_blocked.

New disabled impacts, new cyclic/blocked nodes, or newly added findings cause exit 1. Structural differences alone are reported without treating them as automatically hazardous. The same flawed base and candidate may yield exit 0; use standalone lint to find existing errors. Phandle renumbering does not change path/property identity.
