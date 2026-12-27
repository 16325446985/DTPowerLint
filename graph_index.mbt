///|
fn add_neighbour(
  index : Map[String, Array[String]],
  from : String,
  to : String,
) -> Unit {
  match index.get(from) {
    Some(row) => row.push(to)
    None => index[from] = [to]
  }
}

///|
fn index_edges(edges : Array[SupplyEdge]) -> Map[String, Array[String]] {
  let result : Map[String, Array[String]] = Map([])
  for edge in edges {
    add_neighbour(result, edge.provider, edge.consumer)
  }
  result
}

///|
fn traverse(
  index : Map[String, Array[String]],
  seeds : Array[String],
) -> Array[String] {
  let visited : Map[String, Bool] = Map([])
  let todo : Array[String] = []
  for seed in seeds {
    if !visited.contains(seed) {
      visited[seed] = true
      todo.push(seed)
    }
  }
  let mut pos = 0
  while pos < todo.length() {
    let current = todo[pos]
    pos += 1
    match index.get(current) {
      Some(neighbours) =>
        for n in neighbours {
          if !visited.contains(n) {
            visited[n] = true
            todo.push(n)
          }
        }
      None => ()
    }
  }
  todo.sort()
  todo
}

///|
/// Non-recursive DFS finish order and reverse DFS identify SCC members in O(V+E).
fn cycle_set(
  paths : Array[String],
  edges : Array[SupplyEdge],
  out : Map[String, Array[String]],
) -> Map[String, Bool] {
  let incoming : Map[String, Array[String]] = Map([])
  for e in edges {
    add_neighbour(incoming, e.consumer, e.provider)
  }
  let marked : Map[String, Bool] = Map([])
  let finished : Array[String] = []
  for start in paths {
    if marked.contains(start) {
      continue
    }
    let stack : Array[(String, Int32)] = [(start, 0)]
    marked[start] = true
    while !stack.is_empty() {
      let top = stack.length() - 1
      let (p, i) = stack[top]
      let nexts = out.get(p).unwrap_or([])
      if i >= nexts.length() {
        ignore(stack.pop())
        finished.push(p)
      } else {
        stack[top] = (p, i + 1)
        let n = nexts[i]
        if !marked.contains(n) {
          marked[n] = true
          stack.push((n, 0))
        }
      }
    }
  }
  let assigned : Map[String, Bool] = Map([])
  let cycles : Map[String, Bool] = Map([])
  for k = finished.length() - 1; k >= 0; k = k - 1 {
    let seed = finished[k]
    if assigned.contains(seed) {
      continue
    }
    let component : Array[String] = [seed]
    assigned[seed] = true
    let mut i = 0
    while i < component.length() {
      let item = component[i]
      i += 1
      match incoming.get(item) {
        Some(xs) =>
          for x in xs {
            if !assigned.contains(x) {
              assigned[x] = true
              component.push(x)
            }
          }
        None => ()
      }
    }
    let self_loop = out.get(seed).unwrap_or([]).contains(seed)
    if component.length() > 1 || self_loop {
      for x in component {
        cycles[x] = true
      }
    }
  }
  cycles
}
