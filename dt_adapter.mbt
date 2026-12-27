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
  edges : Array[SupplyEdge]
  findings : Array[Finding]
}

///|
fn walk(
  n : @fdt.Node,
  path : String,
  parent_enabled : Bool,
  known : Map[String, Bool],
  supplies : Array[(String, String, Bytes)],
  findings : Array[Finding],
) -> Unit raise @fdt.FdtError {
  let enabled = match n.property("status") {
    None => parent_enabled
    Some(raw) => {
      let s = @fdt.string_list(raw)
      if s.length() != 1 {
        findings.push({ path, property: "status", code: "malformed-status", })
        false
      } else {
        parent_enabled && (s[0] == "okay" || s[0] == "ok")
      }
    }
  }
  known[path] = enabled
  for p in n.property_names() {
    if p.has_suffix("-supply") {
      match n.property(p) {
        Some(raw) => supplies.push((path, p, raw))
        None => ()
      }
    }
  }
  match n.property("compatible") {
    Some(raw) => {
      let c = @fdt.string_list(raw)
      if c.contains("regulator-fixed") ||
        c.contains("regulator-fixed-clock") ||
        c.contains("regulator-fixed-domain") {
        match
          (
            n.property("regulator-min-microvolt"),
            n.property("regulator-max-microvolt"),
          ) {
          (Some(min), Some(max)) => {
            let vmin = @fdt.cells(min)
            let vmax = @fdt.cells(max)
            if vmin.length() != 1 || vmax.length() != 1 || vmin[0] != vmax[0] {
              findings.push({
                path,
                property: "regulator-min-microvolt",
                code: "fixed-voltage-mismatch",
              })
            }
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
          walk(child, child_path, enabled, known, supplies, findings)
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
  walk(t.root(), "/", true, known, props, findings)
  let handles = t.phandles()
  let edges : Array[SupplyEdge] = []
  let relevant : Map[String, Bool] = Map([])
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
  edges.sort_by(compare_edges)
  findings.sort_by(compare_findings)
  { graph: analyze(nodes, edges), edges, findings, }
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
  added_edges.sort_by(compare_edges)
  removed_edges.sort_by(compare_edges)
  {
    added_edges,
    removed_edges,
    newly_disabled_impacts,
    recovered_impacts,
    newly_cyclic_nodes,
    newly_cycle_blocked,
  }
}
