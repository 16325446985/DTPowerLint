///|
/// An edge identifies the upstream provider and downstream consumer.
/// The property is retained for actionable source diagnostics.
#derive(Eq, Debug)
pub(all) struct SupplyEdge {
  provider : String
  consumer : String
  property : String
}

///|
/// Nodes are fully-qualified DeviceTree paths, not regulator labels.
#derive(Eq, Debug)
pub(all) struct SupplyNode {
  path : String
  enabled : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct GraphReport {
  layers : Array[Array[String]]
  cycle_members : Array[String]
  blocked : Array[String]
  disabled_impact : Array[String]
  missing_endpoints : Array[SupplyEdge]
  duplicate_paths : Array[String]
}

///|
/// Transitive downstream impact, including the seed. Works in cyclic graphs.
pub fn downstream(edges : Array[SupplyEdge], seed : String) -> Array[String] {
  traverse(index_edges(edges), [seed])
}

///|
/// Compute dependency layers and impacts. Layers are graph order, NOT a
/// physical turn-on schedule. Cyclic members are distinguished from descendants.
pub fn analyze(
  nodes : Array[SupplyNode],
  edges : Array[SupplyEdge],
) -> GraphReport {
  let known : Map[String, Bool] = Map([])
  let duplicates : Array[String] = []
  let paths : Array[String] = []
  for node in nodes {
    if known.contains(node.path) {
      if !duplicates.contains(node.path) {
        duplicates.push(node.path)
      }
      // Conflicting repeated input is conservative: any disabled node wins.
      known[node.path] = known[node.path] && node.enabled
    } else {
      known[node.path] = node.enabled
      paths.push(node.path)
    }
  }
  paths.sort()
  duplicates.sort()
  let valid : Array[SupplyEdge] = []
  let unique : Map[(String, String, String), Bool] = Map([])
  let missing : Array[SupplyEdge] = []
  let indegree : Map[String, Int32] = Map([])
  for p in paths {
    indegree[p] = 0
  }
  for edge in edges {
    if known.contains(edge.provider) && known.contains(edge.consumer) {
      // Repeated identical edges do not change the graph.
      let key = (edge.provider, edge.consumer, edge.property)
      if !unique.contains(key) {
        unique[key] = true
        valid.push(edge)
        indegree[edge.consumer] = indegree[edge.consumer] + 1
      }
    } else {
      missing.push(edge)
    }
  }
  missing.sort_by(compare_edges)
  let out = index_edges(valid)
  let layers : Array[Array[String]] = []
  let settled : Map[String, Bool] = Map([])
  let mut frontier = paths.filter(fn(p) { indegree[p] == 0 })
  while !frontier.is_empty() {
    layers.push(frontier)
    let next : Array[String] = []
    for p in frontier {
      settled[p] = true
      match out.get(p) {
        Some(xs) =>
          for n in xs {
            indegree[n] = indegree[n] - 1
            if indegree[n] == 0 {
              next.push(n)
            }
          }
        None => ()
      }
    }
    next.sort()
    frontier = next
  }
  let cycles = cycle_set(paths, valid, out)
  let cycle_members = paths.filter(fn(p) { cycles.contains(p) })
  let blocked = paths.filter(fn(p) {
    !settled.contains(p) && !cycles.contains(p)
  })
  let seeds = paths.filter(fn(p) { !known[p] })
  let disabled_impact = traverse(out, seeds).filter(fn(p) { known[p] })
  {
    layers,
    cycle_members,
    blocked,
    disabled_impact,
    missing_endpoints: missing,
    duplicate_paths: duplicates,
  }
}
