///|
test "layered shared supply graph" {
  let nodes : Array[@dtpowerlint.SupplyNode] = [
    { path: "/load-b", enabled: true, },
    { path: "/root", enabled: true, },
    { path: "/rail", enabled: true, },
    { path: "/load-a", enabled: true, },
  ]
  let edges : Array[@dtpowerlint.SupplyEdge] = [
    { provider: "/root", consumer: "/rail", property: "vin-supply", },
    { provider: "/rail", consumer: "/load-b", property: "vcc-supply", },
    { provider: "/rail", consumer: "/load-a", property: "vcc-supply", },
  ]
  let result = @dtpowerlint.analyze(nodes, edges)
  assert_eq(result.layers, [["/root"], ["/rail"], ["/load-a", "/load-b"]])
  assert_eq(result.cycle_members, [])
}

///|
test "cycle versus downstream blocked" {
  let nodes : Array[@dtpowerlint.SupplyNode] = [
    { path: "/a", enabled: true, },
    { path: "/b", enabled: true, },
    { path: "/c", enabled: true, },
    { path: "/free", enabled: true, },
  ]
  let edges : Array[@dtpowerlint.SupplyEdge] = [
    { provider: "/a", consumer: "/b", property: "vin-supply", },
    { provider: "/b", consumer: "/a", property: "vin-supply", },
    { provider: "/b", consumer: "/c", property: "vcc-supply", },
  ]
  let result = @dtpowerlint.analyze(nodes, edges)
  assert_eq(result.layers, [["/free"]])
  assert_eq(result.cycle_members, ["/a", "/b"])
  assert_eq(result.blocked, ["/c"])
  assert_eq(@dtpowerlint.downstream(edges, "/a"), ["/a", "/b", "/c"])
}

///|
test "disabled upstream propagation and unknown edge" {
  let nodes : Array[@dtpowerlint.SupplyNode] = [
    { path: "/src", enabled: false, },
    { path: "/mid", enabled: true, },
    { path: "/load", enabled: true, },
    { path: "/independent", enabled: true, },
  ]
  let edges : Array[@dtpowerlint.SupplyEdge] = [
    { provider: "/src", consumer: "/mid", property: "vin-supply", },
    { provider: "/mid", consumer: "/load", property: "vdd-supply", },
    { provider: "/unknown", consumer: "/load", property: "io-supply", },
  ]
  let result = @dtpowerlint.analyze(nodes, edges)
  assert_eq(result.disabled_impact, ["/mid", "/load"])
  assert_eq(result.missing_endpoints.length(), 1)
  assert_eq(result.missing_endpoints[0].property, "io-supply")
}

///|
test "duplicate paths and self loop" {
  let nodes : Array[@dtpowerlint.SupplyNode] = [
    { path: "/a", enabled: true, },
    { path: "/a", enabled: false, },
  ]
  let e : @dtpowerlint.SupplyEdge = {
    provider: "/a",
    consumer: "/a",
    property: "vin-supply",
  }
  let result = @dtpowerlint.analyze(nodes, [e, e])
  assert_eq(result.duplicate_paths, ["/a"])
  assert_eq(result.cycle_members, ["/a"])
  assert_eq(result.blocked, [])
}

///|
test "long chain and isolated SCC use iterative traversal" {
  let nodes : Array[@dtpowerlint.SupplyNode] = []
  let edges : Array[@dtpowerlint.SupplyEdge] = []
  for i in 0..<1200 {
    nodes.push({ path: "/n\{i}", enabled: i != 0, })
    if i > 0 {
      edges.push({
        provider: "/n\{i-1}",
        consumer: "/n\{i}",
        property: "vin-supply",
      })
    }
  }
  for p in ["/loop-a", "/loop-b", "/blocked"] {
    nodes.push({ path: p, enabled: true, })
  }
  edges.push({
    provider: "/loop-a",
    consumer: "/loop-b",
    property: "vin-supply",
  })
  edges.push({
    provider: "/loop-b",
    consumer: "/loop-a",
    property: "vin-supply",
  })
  edges.push({
    provider: "/loop-b",
    consumer: "/blocked",
    property: "vcc-supply",
  })
  let result = @dtpowerlint.analyze(nodes, edges)
  assert_eq(result.layers.length(), 1200)
  assert_eq(result.disabled_impact.length(), 1199)
  assert_eq(result.cycle_members, ["/loop-a", "/loop-b"])
  assert_eq(result.blocked, ["/blocked"])
}
