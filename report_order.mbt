///|
/// Canonical ordering independent of input property/node declaration order.
fn compare_edges(a : SupplyEdge, b : SupplyEdge) -> Int32 {
  let p = a.provider.compare(b.provider)
  if p != 0 {
    return p
  }
  let c = a.consumer.compare(b.consumer)
  if c != 0 {
    return c
  }
  a.property.compare(b.property)
}

///|
fn compare_findings(a : Finding, b : Finding) -> Int32 {
  let p = a.path.compare(b.path)
  if p != 0 {
    return p
  }
  let k = a.property.compare(b.property)
  if k != 0 {
    return k
  }
  a.code.compare(b.code)
}
