///|
fn dot_quote(s : String) -> String {
  // DOT uses quoted labels; JSON quoting safely escapes quotes, slashes, newlines.
  Json::string(s).stringify(escape_slash=false)
}

///|
/// Graphviz representation without relying on a renderer or filesystem.
pub fn DeviceReport::to_dot(self : DeviceReport) -> String {
  let lines : Array[String] = [
    "digraph supply {", "  rankdir=LR;", "  node [shape=box];",
  ]
  for node in self.nodes {
    let attrs = if self.graph.cycle_members.contains(node.path) {
      "color=red, style=bold"
    } else if !node.enabled {
      "style=dashed, color=gray"
    } else if self.graph.disabled_impact.contains(node.path) {
      "color=orange, style=bold"
    } else if self.graph.blocked.contains(node.path) {
      "color=purple, style=dotted"
    } else {
      "color=black"
    }
    lines.push("  " + dot_quote(node.path) + " [" + attrs + "];")
  }
  for edge in self.edges {
    lines.push(
      "  " +
      dot_quote(edge.provider) +
      " -> " +
      dot_quote(edge.consumer) +
      " [label=" +
      dot_quote(edge.property) +
      "];",
    )
  }
  lines.push("}")
  lines.join("\n")
}
