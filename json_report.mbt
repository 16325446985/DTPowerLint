///|
fn edge_json(e : SupplyEdge) -> Json {
  {
    "provider": Json::string(e.provider),
    "consumer": Json::string(e.consumer),
    "property": Json::string(e.property),
  }
}

///|
fn string_array(values : Array[String]) -> Json {
  Json::array(values.map(Json::string))
}

///|
/// Diagnostic status, independent of file I/O. It is deliberately conservative.
pub fn DeviceReport::has_issues(self : DeviceReport) -> Bool {
  !self.findings.is_empty() ||
  !self.graph.cycle_members.is_empty() ||
  !self.graph.disabled_impact.is_empty() ||
  !self.graph.missing_endpoints.is_empty() ||
  !self.graph.duplicate_paths.is_empty()
}

///|
/// Stable, versioned JSON suitable for CI consumption.
pub fn DeviceReport::to_json(self : DeviceReport) -> Json {
  {
    "schema_version": Json::number(1.0),
    "kind": Json::string("power-report"),
    "has_issues": Json::boolean(self.has_issues()),
    "nodes": Json::array(
      self.nodes.map(fn(n) {
        { "path": Json::string(n.path), "enabled": Json::boolean(n.enabled) }
      }),
    ),
    "edges": Json::array(self.edges.map(edge_json)),
    "findings": Json::array(
      self.findings.map(fn(f) {
        {
          "path": Json::string(f.path),
          "property": Json::string(f.property),
          "code": Json::string(f.code),
        }
      }),
    ),
    "graph": {
      "layers": Json::array(self.graph.layers.map(string_array)),
      "cycle_members": string_array(self.graph.cycle_members),
      "cycle_blocked": string_array(self.graph.blocked),
      "disabled_impact": string_array(self.graph.disabled_impact),
      "missing_endpoints": Json::array(
        self.graph.missing_endpoints.map(edge_json),
      ),
      "duplicate_paths": string_array(self.graph.duplicate_paths),
    },
  }
}

///|
fn finding_json(f : Finding) -> Json {
  {
    "path": Json::string(f.path),
    "property": Json::string(f.property),
    "code": Json::string(f.code),
  }
}

///|
fn node_json(n : SupplyNode) -> Json {
  { "path": Json::string(n.path), "enabled": Json::boolean(n.enabled) }
}

///|
/// Structural changes are reported, not all treated as regressions.
pub fn PowerChange::has_regressions(self : PowerChange) -> Bool {
  !self.newly_disabled_impacts.is_empty() ||
  !self.newly_cyclic_nodes.is_empty() ||
  !self.newly_cycle_blocked.is_empty() ||
  !self.added_findings.is_empty()
}

///|
/// Versioned machine-readable semantic diff.
pub fn PowerChange::to_json(self : PowerChange) -> Json {
  {
    "schema_version": Json::number(1.0),
    "kind": Json::string("power-diff"),
    "has_regressions": Json::boolean(self.has_regressions()),
    "added_edges": Json::array(self.added_edges.map(edge_json)),
    "removed_edges": Json::array(self.removed_edges.map(edge_json)),
    "newly_disabled_impacts": string_array(self.newly_disabled_impacts),
    "recovered_impacts": string_array(self.recovered_impacts),
    "newly_cyclic_nodes": string_array(self.newly_cyclic_nodes),
    "newly_cycle_blocked": string_array(self.newly_cycle_blocked),
    "added_findings": Json::array(self.added_findings.map(finding_json)),
    "resolved_findings": Json::array(self.resolved_findings.map(finding_json)),
    "added_nodes": Json::array(self.added_nodes.map(node_json)),
    "removed_nodes": Json::array(self.removed_nodes.map(node_json)),
    "status_changes": Json::array(self.status_changes.map(node_json)),
  }
}
