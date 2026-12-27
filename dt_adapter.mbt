///|
#derive(Eq, Debug)
pub(all) struct Finding {
  path : String
  property : String
  code : String
}

///|
#derive(Eq, Debug)
pub(all) struct DeviceReport {
  graph : GraphReport
  nodes : Array[SupplyNode]
  edges : Array[SupplyEdge]
  findings : Array[Finding]
}

///|
/// Decode property payloads without discarding unrelated diagnostics.
fn safe_strings(raw : Bytes) -> Array[String]? {
  Some(@fdt.string_list(raw)) catch {
    _ => None
  }
}

///|
fn inspect_status(
  raw : Bytes,
  path : String,
  findings : Array[Finding],
) -> Bool {
  match safe_strings(raw) {
    Some([s]) =>
      if s == "okay" || s == "ok" {
        true
      } else {
        if !(s == "disabled" ||
          s == "reserved" ||
          s == "fail" ||
          s.has_prefix("fail-")) {
          findings.push({ path, property: "status", code: "unknown-status", })
        }
        false
      }
    _ => {
      findings.push({ path, property: "status", code: "malformed-status", })
      false
    }
  }
}

///|
fn voltage_cell(
  n : @fdt.Node,
  path : String,
  prop : String,
  findings : Array[Finding],
) -> UInt32? {
  match n.property(prop) {
    None => None
    Some(raw) =>
      if raw.length() != 4 {
        findings.push({
          path,
          property: prop,
          code: "invalid-voltage-cell-count",
        })
        None
      } else {
        Some(@fdt.cells(raw)[0]) catch {
          _ => {
            findings.push({
              path,
              property: prop,
              code: "invalid-voltage-cell",
            })
            None
          }
        }
      }
  }
}

///|
fn walk(
  n : @fdt.Node,
  path : String,
  parent_enabled : Bool,
  known : Map[String, Bool],
  standalone : Map[String, Bool],
  supplies : Array[(String, String, Bytes)],
  findings : Array[Finding],
) -> Unit raise @fdt.FdtError {
  let enabled = match n.property("status") {
    None => parent_enabled
    Some(raw) => {
      let local_enabled = inspect_status(raw, path, findings)
      parent_enabled && local_enabled
    }
  }
  known[path] = enabled
  if n.property("regulator-name") is Some(_) {
    standalone[path] = true
  }
  for p in n.property_names() {
    if p.has_suffix("-supply") {
      match n.property(p) {
        Some(raw) => supplies.push((path, p, raw))
        None => ()
      }
    }
  }
  match n.property("compatible") {
    Some(raw) =>
      match safe_strings(raw) {
        None =>
          findings.push({
            path,
            property: "compatible",
            code: "malformed-compatible",
          })
        Some(c) =>
          if c.contains("regulator-fixed") ||
            c.contains("regulator-fixed-clock") ||
            c.contains("regulator-fixed-domain") {
            standalone[path] = true
            let min = voltage_cell(n, path, "regulator-min-microvolt", findings)
            let max = voltage_cell(n, path, "regulator-max-microvolt", findings)
            match (min, max) {
              (Some(vmin), Some(vmax)) =>
                if vmin != vmax {
                  findings.push({
                    path,
                    property: "regulator-min-microvolt",
                    code: "fixed-voltage-mismatch",
                  })
                }
              _ => ()
            }
          }
      }
    None => ()
  }
  for name in n.child_names() {
    // DeviceTree metadata is not a hardware consumer.
    if !(path == "/" &&
      (
        name == "__symbols__" ||
        name == "__fixups__" ||
        name == "__local_fixups__"
      )) {
      match n.child(name) {
        Some(child) => {
          let child_path = if path == "/" {
            "/" + name
          } else {
            path + "/" + name
          }
          walk(
            child, child_path, enabled, known, standalone, supplies, findings,
          )
        }
        None => ()
      }
    }
  }
}

///|
/// Analyze a decoded device tree using MoonFDT. A malformed wire format or
/// duplicate phandle is returned by the codec as an explicit error.
pub fn analyze_tree(t : @fdt.Tree) -> DeviceReport raise @fdt.FdtError {
  let known : Map[String, Bool] = Map([])
  let props : Array[(String, String, Bytes)] = []
  let findings : Array[Finding] = []
  let relevant : Map[String, Bool] = Map([])
  walk(t.root(), "/", true, known, relevant, props, findings)
  let handles = t.phandles()
  let edges : Array[SupplyEdge] = []
  for item in props {
    let (consumer, p, raw) = item
    relevant[consumer] = true
    if raw.length() != 4 {
      findings.push({
        path: consumer,
        property: p,
        code: "invalid-supply-cell-count",
      })
    } else {
      let h = @fdt.cells(raw)[0]
      match handles.get(h) {
        None =>
          findings.push({
            path: consumer,
            property: p,
            code: "unresolved-supply-phandle",
          })
        Some(provider) =>
          if known.contains(provider) {
            relevant[provider] = true
            edges.push({ provider, consumer, property: p, })
          } else {
            findings.push({
              path: consumer,
              property: p,
              code: "supply-provider-not-device",
            })
          }
      }
    }
  }
  let nodes : Array[SupplyNode] = []
  for path, _ in relevant {
    nodes.push({ path, enabled: known[path], })
  }
  nodes.sort_by(fn(a, b) { a.path.compare(b.path) })
  edges.sort_by(compare_edges)
  findings.sort_by(compare_findings)
  { graph: analyze(nodes, edges), nodes, edges, findings, }
}

///|
/// Decode actual DTB bytes (upstream codec), then lint.
pub fn analyze_dtb(bytes : Bytes) -> DeviceReport raise @fdt.FdtError {
  analyze_tree(@fdt.decode(bytes))
}

///|
#derive(Eq, Debug)
pub(all) struct PowerChange {
  added_edges : Array[SupplyEdge]
  removed_edges : Array[SupplyEdge]
  newly_disabled_impacts : Array[String]
  recovered_impacts : Array[String]
  newly_cyclic_nodes : Array[String]
  newly_cycle_blocked : Array[String]
  added_findings : Array[Finding]
  resolved_findings : Array[Finding]
  added_nodes : Array[SupplyNode]
  removed_nodes : Array[SupplyNode]
  status_changes : Array[SupplyNode]
}

///|
/// Semantic comparison independent of DTB phandle numbering.
/// Node paths + property names carry identity; this is not a voltage timing simulation.
pub fn compare_power(
  before : DeviceReport,
  after : DeviceReport,
) -> PowerChange {
  let added_edges = after.edges.filter(fn(e) { !before.edges.contains(e) })
  let removed_edges = before.edges.filter(fn(e) { !after.edges.contains(e) })
  let newly_disabled_impacts = after.graph.disabled_impact.filter(fn(p) {
    !before.graph.disabled_impact.contains(p)
  })
  let recovered_impacts = before.graph.disabled_impact.filter(fn(p) {
    !after.graph.disabled_impact.contains(p)
  })
  let newly_cyclic_nodes = after.graph.cycle_members.filter(fn(p) {
    !before.graph.cycle_members.contains(p)
  })
  let newly_cycle_blocked = after.graph.blocked.filter(fn(p) {
    !before.graph.blocked.contains(p)
  })
  let added_findings = after.findings.filter(fn(f) {
    !before.findings.contains(f)
  })
  let resolved_findings = before.findings.filter(fn(f) {
    !after.findings.contains(f)
  })
  let bpaths : Map[String, Bool] = Map([])
  let apaths : Map[String, Bool] = Map([])
  for n in before.nodes {
    bpaths[n.path] = n.enabled
  }
  for n in after.nodes {
    apaths[n.path] = n.enabled
  }
  let added_nodes = after.nodes.filter(fn(n) { !bpaths.contains(n.path) })
  let removed_nodes = before.nodes.filter(fn(n) { !apaths.contains(n.path) })
  let status_changes = after.nodes.filter(fn(n) {
    match bpaths.get(n.path) {
      Some(enabled) => enabled != n.enabled
      None => false
    }
  })
  added_edges.sort_by(compare_edges)
  removed_edges.sort_by(compare_edges)
  {
    added_edges,
    removed_edges,
    newly_disabled_impacts,
    recovered_impacts,
    newly_cyclic_nodes,
    newly_cycle_blocked,
    added_findings,
    resolved_findings,
    added_nodes,
    removed_nodes,
    status_changes,
  }
}
