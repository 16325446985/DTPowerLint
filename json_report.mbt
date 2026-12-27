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
