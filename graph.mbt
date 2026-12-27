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
  let visited : Map[String, Bool] = Map([])
  let queue : Array[String] = [seed]
  visited[seed] = true
  let mut pos = 0
  while pos < queue.length() {
    let current = queue[pos]
    pos += 1
    for edge in edges {
      if edge.provider == current && !visited.contains(edge.consumer) {
        visited[edge.consumer] = true
        queue.push(edge.consumer)
      }
    }
  }
  queue.sort()
  queue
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
  let missing : Array[SupplyEdge] = []
  let indegree : Map[String, Int32] = Map([])
  for p in paths {
    indegree[p] = 0
  }
  for edge in edges {
    if known.contains(edge.provider) && known.contains(edge.consumer) {
      // Repeated identical edges do not change the graph.
      if !valid.contains(edge) {
        valid.push(edge)
        indegree[edge.consumer] = indegree[edge.consumer] + 1
      }
    } else {
      missing.push(edge)
    }
  }
  missing.sort_by(compare_edges)
  let layers : Array[Array[String]] = []
  let settled : Map[String, Bool] = Map([])
  let mut scanning = true
  while scanning {
    let layer : Array[String] = []
    for p in paths {
      if !settled.contains(p) && indegree[p] == 0 {
        layer.push(p)
      }
    }
    if layer.length() == 0 {
      scanning = false
    } else {
      layers.push(layer)
      for p in layer {
        settled[p] = true
        for edge in valid {
          if edge.provider == p {
            indegree[edge.consumer] = indegree[edge.consumer] - 1
          }
        }
      }
    }
  }
  let cycle_members : Array[String] = []
  let blocked : Array[String] = []
  // Only unresolved nodes need a cycle membership query. Self-loops included.
  for p in paths {
    if !settled.contains(p) {
      let mut is_cycle = false
      for edge in valid {
        if edge.provider == p && downstream(valid, edge.consumer).contains(p) {
          is_cycle = true
          break
        }
      }
      if is_cycle {
        cycle_members.push(p)
      } else {
        blocked.push(p)
      }
    }
  }
  let impacted : Map[String, Bool] = Map([])
  for p in paths {
    if !known[p] {
      for q in downstream(valid, p) {
        if known[q] {
          impacted[q] = true
        }
      }
    }
  }
  let disabled_impact : Array[String] = []
  for p in paths {
    if impacted.contains(p) {
      disabled_impact.push(p)
    }
  }
  {
    layers,
    cycle_members,
    blocked,
    disabled_impact,
    missing_endpoints: missing,
    duplicate_paths: duplicates,
  }
}
