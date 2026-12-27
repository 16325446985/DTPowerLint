///|
test "actual DTB roundtrip and supply diagnostics" {
  let t = @fdt.Tree::new()
  let root = t.root()
  let src = @fdt.Node::new("source")
  src.set("phandle", b"\x00\x00\x00\x01")
  src.set("status", b"disabled\x00")
  src.set("compatible", b"regulator-fixed\x00")
  src.set("regulator-min-microvolt", b"\x00\x01\x00\x00")
  src.set("regulator-max-microvolt", b"\x00\x02\x00\x00")
  root.add(src)
  let regulator = @fdt.Node::new("regulator")
  regulator.set("phandle", b"\x00\x00\x00\x02")
  regulator.set("vin-supply", b"\x00\x00\x00\x01")
  root.add(regulator)
  let consumer = @fdt.Node::new("consumer")
  consumer.set("vdd-supply", b"\x00\x00\x00\x02")
  consumer.set("bad-supply", b"\x00\x00\x00\x77")
  consumer.set("malformed-supply", b"\x00")
  root.add(consumer)
  let report = @dtpowerlint.analyze_dtb(@fdt.encode(t))
  assert_eq(report.edges.length(), 2)
  assert_eq(report.graph.disabled_impact, ["/consumer", "/regulator"])
  assert_eq(report.findings.length(), 3)
  assert_true(
    report.findings.contains({
      path: "/source",
      property: "regulator-min-microvolt",
      code: "fixed-voltage-mismatch",
    }),
  )
  assert_true(
    report.findings.contains({
      path: "/consumer",
      property: "bad-supply",
      code: "unresolved-supply-phandle",
    }),
  )
}

///|
test "disabled status inherited through parent bus" {
  let t = @fdt.Tree::new()
  let bus = @fdt.Node::new("bus")
  bus.set("status", b"disabled\x00")
  let regulator = @fdt.Node::new("regulator")
  regulator.set("phandle", b"\x00\x00\x00\x01")
  bus.add(regulator)
  t.root().add(bus)
  let load = @fdt.Node::new("load")
  load.set("vcc-supply", b"\x00\x00\x00\x01")
  t.root().add(load)
  let report = @dtpowerlint.analyze_dtb(@fdt.encode(t))
  assert_eq(report.graph.disabled_impact, ["/load"])
}

///|
test "power change blast radius under phandle renumber" {
  let a = @fdt.Tree::new()
  let src = @fdt.Node::new("source")
  src.set("phandle", b"\x00\x00\x00\x01")
  a.root().add(src)
  let load = @fdt.Node::new("load")
  load.set("vcc-supply", b"\x00\x00\x00\x01")
  a.root().add(load)
  let before = @dtpowerlint.analyze_dtb(@fdt.encode(a))
  src.set("phandle", b"\x00\x00\x00\x09")
  load.set("vcc-supply", b"\x00\x00\x00\x09")
  src.set("status", b"disabled\x00")
  let after = @dtpowerlint.analyze_dtb(@fdt.encode(a))
  let change = @dtpowerlint.compare_power(before, after)
  assert_eq(change.added_edges, [])
  assert_eq(change.removed_edges, [])
  assert_eq(change.newly_disabled_impacts, ["/load"])
}

///|
test "declaration order does not change report" {
  let a = @fdt.Tree::new()
  let b = @fdt.Tree::new()
  let src = @fdt.Node::new("source")
  src.set("phandle", b"\x00\x00\x00\x01")
  let c = @fdt.Node::new("a")
  c.set("z-supply", b"\x00\x00\x00\x01")
  c.set("a-supply", b"\x00\x00\x00\x01")
  let d = @fdt.Node::new("b")
  d.set("x-supply", b"\x00\x00\x00\x09")
  a.root().add(src)
  a.root().add(c)
  a.root().add(d)
  b.root().add(d)
  b.root().add(c)
  b.root().add(src)
  assert_eq(@dtpowerlint.analyze_tree(a), @dtpowerlint.analyze_tree(b))
}

///|
test "malformed local properties preserve other diagnostics" {
  let t = @fdt.Tree::new()
  let n = @fdt.Node::new("bad")
  n.set("status", b"okay") // missing terminating NUL
  n.set("compatible", b"regulator-fixed\x00")
  n.set("regulator-min-microvolt", b"\x00")
  n.set("regulator-max-microvolt", b"\x00\x00\x00\x01")
  n.set("phandle", b"\x00\x00\x00\x01")
  t.root().add(n)
  let load = @fdt.Node::new("load")
  load.set("vdd-supply", b"\x00\x00\x00\x01")
  load.set("bad-supply", b"\x00\x00\x00\xff")
  t.root().add(load)
  let r = @dtpowerlint.analyze_tree(t)
  assert_eq(r.findings.length(), 3)
  assert_true(
    r.findings.contains({
      path: "/bad",
      property: "status",
      code: "malformed-status",
    }),
  )
  assert_true(
    r.findings.contains({
      path: "/bad",
      property: "regulator-min-microvolt",
      code: "invalid-voltage-cell-count",
    }),
  )
  assert_eq(r.graph.disabled_impact, ["/load"])
}

///|
test "standalone rails are visible without device supply consumers" {
  let tree = @fdt.Tree::new()
  let standalone = @fdt.Node::new("rail")
  standalone.set("regulator-name", b"example\x00")
  standalone.set("status", b"disabled\x00")
  tree.root().add(standalone)
  let ordinary = @fdt.Node::new("unrelated")
  tree.root().add(ordinary)
  let r = @dtpowerlint.analyze_tree(tree)
  assert_eq(r.nodes, [{ path: "/rail", enabled: false, }])
  assert_eq(r.graph.layers, [["/rail"]])
  assert_eq(r.graph.disabled_impact, [])
  assert_eq(r.edges, [])
}

///|
test "machine report schema and status" {
  let t = @fdt.Tree::new()
  let r = @dtpowerlint.analyze_tree(t)
  let expected : Json = {
    "schema_version": Json::number(1.0),
    "kind": Json::string("power-report"),
    "has_issues": Json::boolean(false),
    "nodes": Json::array([]),
    "edges": Json::array([]),
    "findings": Json::array([]),
    "graph": {
      "layers": Json::array([]),
      "cycle_members": Json::array([]),
      "cycle_blocked": Json::array([]),
      "disabled_impact": Json::array([]),
      "missing_endpoints": Json::array([]),
      "duplicate_paths": Json::array([]),
    },
  }
  assert_true(Json::equal(r.to_json(), expected))
  assert_false(r.has_issues())
}

///|
test "DOT escaping and diagnostic styles" {
  let nodes : Array[@dtpowerlint.SupplyNode] = [
    { path: "/source", enabled: false, },
    { path: "/load", enabled: true, },
  ]
  let edges : Array[@dtpowerlint.SupplyEdge] = [
    { provider: "/source", consumer: "/load", property: "vdd\"-supply", },
  ]
  let r : @dtpowerlint.DeviceReport = {
    graph: @dtpowerlint.analyze(nodes, edges),
    nodes,
    edges,
    findings: [],
  }
  let dot = r.to_dot()
  assert_true(dot.contains("\"/source\" [style=dashed, color=gray]"))
  assert_true(dot.contains("\"/load\" [color=orange, style=bold]"))
  assert_true(dot.contains("label=\"vdd\\\"-supply\""))
}

///|
test "semantic diff distinguishes risk from topology change and recovery" {
  let t = @fdt.Tree::new()
  let source = @fdt.Node::new("source")
  source.set("phandle", b"\x00\x00\x00\x01")
  t.root().add(source)
  let load = @fdt.Node::new("load")
  load.set("vdd-supply", b"\x00\x00\x00\x01")
  t.root().add(load)
  let before = @dtpowerlint.analyze_tree(t)
  source.set("status", b"disabled\x00")
  let after = @dtpowerlint.analyze_tree(t)
  let forward = @dtpowerlint.compare_power(before, after)
  assert_true(forward.has_regressions())
  assert_eq(forward.status_changes, [{ path: "/source", enabled: false, }])
  let reverse = @dtpowerlint.compare_power(after, before)
  assert_false(reverse.has_regressions())
  assert_eq(reverse.recovered_impacts, ["/load"])
  let same = @dtpowerlint.compare_power(after, after)
  assert_false(same.has_regressions())
}
