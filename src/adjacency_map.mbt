///|
/// # AdjacencyMap — the canonical graph representation
///
/// Stores a directed graph as `Map[Int, Array[Int]]` where each key is a
/// vertex and its value is the list of successor vertices. This is the
/// standard "adjacency list" representation used in most graph textbooks.
///
/// ## Key invariant
///
/// Every vertex that appears as an edge target also exists as a key in the
/// map (with an empty successor list if it has no outgoing edges). This
/// means `adjacency.keys() == vertex_set` — you never have a "dangling"
/// edge pointing to a vertex that doesn't exist in the map.
///
/// ## Algebraic graph operations
///
/// AdjacencyMap supports the four algebraic graph operations from
/// Mokhov's "Algebraic Graphs with Class" (2017):
///
/// - `empty()` — the empty graph (no vertices, no edges)
/// - `vertex(v)` — a single vertex with no edges
/// - `overlay(g1, g2)` — union of vertices and edges
/// - `connect(g1, g2)` — overlay + all edges from g1's vertices to g2's
///
/// These satisfy the algebraic graph axioms (overlay is commutative and
/// associative, connect is associative, connect distributes over overlay).
///
/// ## Performance characteristics
///
/// | Operation      | Time complexity |
/// |----------------|-----------------|
/// | from_edges     | O(E) amortized  |
/// | has_vertex     | O(1)            |
/// | has_edge       | O(degree)       |
/// | overlay        | O(V + E)        |
/// | connect        | O(V1 * V2 + E)  |
/// | transpose      | O(1)            |
/// | vertex_count   | O(1)            |
/// | edge_count     | O(V)            |
pub struct AdjacencyMap {
  adjacency : Map[Int32, Array[Int32]]
  predecessors : Map[Int32, Array[Int32]]
}

///|
/// The empty graph: no vertices, no edges.
/// Identity element for both overlay and connect.
pub fn AdjacencyMap::empty() -> AdjacencyMap {
  { adjacency: Map([]), predecessors: Map([]), }
}

///|
/// A graph with a single vertex and no edges.
pub fn AdjacencyMap::vertex(v : Int32) -> AdjacencyMap {
  let m : Map[Int32, Array[Int32]] = Map([])
  m[v] = []
  let r : Map[Int32, Array[Int32]] = Map([])
  r[v] = []
  { adjacency: m, predecessors: r, }
}

///|
/// A graph with a single directed edge u -> v.
/// Both u and v are added as vertices (maintaining the key invariant).
pub fn AdjacencyMap::edge(u : Int32, v : Int32) -> AdjacencyMap {
  let m : Map[Int32, Array[Int32]] = Map([])
  let r : Map[Int32, Array[Int32]] = Map([])
  m[u] = [v]
  r[v] = [u]
  if u != v {
    m[v] = []
    r[u] = []
  }
  { adjacency: m, predecessors: r, }
}

///|
/// Build a graph from an array of directed edges.
/// Duplicate edges are silently ignored. All endpoints are registered
/// as vertices (maintaining the key invariant).
///
/// Uses `HashSet` internally for O(1) duplicate edge detection.
pub fn AdjacencyMap::from_edges(edges : Array[(Int32, Int32)]) -> AdjacencyMap {
  let m : Map[Int32, Array[Int32]] = Map([])
  let r : Map[Int32, Array[Int32]] = Map([])
  let seen : Map[Int32, @hashset.HashSet[Int32]] = Map([])
  for edge in edges {
    let u = edge.0
    let v = edge.1
    let is_new = match seen.get(u) {
      Some(set) =>
        if set.contains(v) {
          false
        } else {
          set.insert(v)
          match m.get(u) {
            Some(arr) => arr.push(v)
            None => m[u] = [v]
          }
          true
        }
      None => {
        let set : @hashset.HashSet[Int32] = @hashset.HashSet([])
        set.insert(v)
        seen[u] = set
        m[u] = [v]
        true
      }
    }
    if is_new {
      match r.get(v) {
        Some(arr) => arr.push(u)
        None => r[v] = [u]
      }
    }
    if !m.contains(v) {
      m[v] = []
    }
    if !r.contains(u) {
      r[u] = []
    }
  }
  { adjacency: m, predecessors: r, }
}

///|
/// Overlay: union of two graphs' vertices and edges.
///
/// `overlay(G1, G2)` contains every vertex and edge from both G1 and G2.
/// This is the graph analogue of set union. Overlay is commutative and
/// associative: `overlay(a, b) == overlay(b, a)`.
///
/// Uses `HashSet` internally for O(1) duplicate edge detection.
pub fn AdjacencyMap::overlay(
  self : AdjacencyMap,
  other : AdjacencyMap,
) -> AdjacencyMap {
  fn merge_maps(
    a : Map[Int32, Array[Int32]],
    b : Map[Int32, Array[Int32]],
  ) -> Map[Int32, Array[Int32]] {
    let m : Map[Int32, Array[Int32]] = Map([])
    let seen : Map[Int32, @hashset.HashSet[Int32]] = Map([])
    for k, v in a {
      let arr = v.copy()
      m[k] = arr
      let set : @hashset.HashSet[Int32] = @hashset.HashSet([])
      for elem in arr {
        set.insert(elem)
      }
      seen[k] = set
    }
    for k, v in b {
      match m.get(k) {
        Some(existing) => {
          let set = match seen.get(k) {
            Some(s) => s
            None => {
              let s : @hashset.HashSet[Int32] = @hashset.HashSet([])
              seen[k] = s
              s
            }
          }
          for elem in v {
            if !set.contains(elem) {
              set.insert(elem)
              existing.push(elem)
            }
          }
        }
        None => {
          m[k] = v.copy()
          let set : @hashset.HashSet[Int32] = @hashset.HashSet([])
          for elem in v {
            set.insert(elem)
          }
          seen[k] = set
        }
      }
    }
    m
  }

  {
    adjacency: merge_maps(self.adjacency, other.adjacency),
    predecessors: merge_maps(self.predecessors, other.predecessors),
  }
}

///|
/// Connect: overlay + all cross-edges from self's vertices to other's.
///
/// `connect(G1, G2)` contains everything from `overlay(G1, G2)` plus
/// a directed edge from every vertex in G1 to every vertex in G2.
/// Connect is associative but NOT commutative.
///
/// This is the key operation that makes algebraic graph construction
/// possible — `connect(vertex(1), vertex(2))` creates the edge 1 -> 2.
///
/// Uses `HashSet` internally for O(1) duplicate edge detection.
pub fn AdjacencyMap::connect(
  self : AdjacencyMap,
  other : AdjacencyMap,
) -> AdjacencyMap {
  let base = self.overlay(other)
  let m = base.adjacency
  let r = base.predecessors
  let other_vertices : Array[Int32] = []
  for k, _ in other.adjacency {
    other_vertices.push(k)
  }
  let self_vertices : Array[Int32] = []
  for k, _ in self.adjacency {
    self_vertices.push(k)
  }
  fn add_cross_edges(
    map : Map[Int32, Array[Int32]],
    sources : Array[Int32],
    targets : Array[Int32],
  ) -> Unit {
    for u in sources {
      let current = match map.get(u) {
        Some(s) => s
        None => []
      }
      let set : @hashset.HashSet[Int32] = @hashset.HashSet([])
      for elem in current {
        set.insert(elem)
      }
      for v in targets {
        if !set.contains(v) {
          set.insert(v)
          current.push(v)
        }
      }
      map[u] = current
    }
  }

  add_cross_edges(m, self_vertices, other_vertices)
  add_cross_edges(r, other_vertices, self_vertices)
  { adjacency: m, predecessors: r, }
}

///|
/// All vertices as an array.
pub fn AdjacencyMap::vertex_list(self : AdjacencyMap) -> Array[Int32] {
  let result : Array[Int32] = []
  for k, _ in self.adjacency {
    result.push(k)
  }
  result
}

///|
/// All edges as (source, target) pairs.
pub fn AdjacencyMap::edge_list(self : AdjacencyMap) -> Array[(Int32, Int32)] {
  let result : Array[(Int32, Int32)] = []
  for u, succs in self.adjacency {
    for v in succs {
      result.push((u, v))
    }
  }
  result
}

///|
/// Successor vertices of v (vertices reachable by one edge from v).
pub fn AdjacencyMap::successor_list(
  self : AdjacencyMap,
  v : Int32,
) -> Array[Int32] {
  match self.adjacency.get(v) {
    Some(s) => s.copy()
    None => []
  }
}

///|
pub fn AdjacencyMap::has_edge(
  self : AdjacencyMap,
  u : Int32,
  v : Int32,
) -> Bool {
  match self.adjacency.get(u) {
    Some(s) => s.contains(v)
    None => false
  }
}

///|
/// Count all edges. O(V) — sums successor list lengths.
pub fn AdjacencyMap::edge_count(self : AdjacencyMap) -> Int32 {
  for _, v in self.adjacency; count = 0 {
    continue count + v.length()
  } nobreak {
    count
  }
}

///|
/// Reverse all edge directions. O(1) — swaps forward and reverse maps.
///
/// The original and transposed graph share underlying map data (shallow copy).
/// This is safe because AdjacencyMap is treated as immutable after construction.
pub fn AdjacencyMap::transpose(self : AdjacencyMap) -> AdjacencyMap {
  { adjacency: self.predecessors, predecessors: self.adjacency, }
}

///|
/// Remove all self-loops (edges v -> v) from the graph.
/// Returns a new graph with the same vertex set but no self-loops.
pub fn AdjacencyMap::remove_self_loops(self : AdjacencyMap) -> AdjacencyMap {
  let m : Map[Int32, Array[Int32]] = Map([])
  let r : Map[Int32, Array[Int32]] = Map([])
  for k, succs in self.adjacency {
    let filtered : Array[Int32] = []
    for v in succs {
      if v != k {
        filtered.push(v)
      }
    }
    m[k] = filtered
  }
  for k, preds in self.predecessors {
    let filtered : Array[Int32] = []
    for v in preds {
      if v != k {
        filtered.push(v)
      }
    }
    r[k] = filtered
  }
  { adjacency: m, predecessors: r, }
}

///|
/// Show implementation for AdjacencyMap.
/// Format: `AdjacencyMap({1: [2, 3], 2: []})`
pub impl Show for AdjacencyMap with fn output(self, logger) {
  logger.write_string("AdjacencyMap({")
  let keys : Array[Int32] = []
  for k, _ in self.adjacency {
    keys.push(k)
  }
  keys.sort()
  for i, k in keys {
    if i > 0 {
      logger.write_string(", ")
    }
    logger.write_string(k.to_string())
    logger.write_string(": [")
    let succs = match self.adjacency.get(k) {
      Some(s) => s
      None => []
    }
    let sorted = succs.copy()
    sorted.sort()
    for j, v in sorted {
      if j > 0 {
        logger.write_string(", ")
      }
      logger.write_string(v.to_string())
    }
    logger.write_string("]")
  }
  logger.write_string("})")
}

///|
/// Debug implementation for AdjacencyMap.
/// Produces structured Repr for inspect/debugging tools.
pub impl Debug for AdjacencyMap with fn to_repr(self) {
  let entries : Array[(@debug.Repr, @debug.Repr)] = []
  let keys : Array[Int32] = []
  for k, _ in self.adjacency {
    keys.push(k)
  }
  keys.sort()
  for k in keys {
    let succs = match self.adjacency.get(k) {
      Some(s) => s
      None => []
    }
    let sorted = succs.copy()
    sorted.sort()
    entries.push((Repr(k), @debug.Repr::array(sorted.map(fn(v) { Repr(v) }))))
  }
  @debug.Repr::opaque_("AdjacencyMap", @debug.Repr::map(entries))
}

///|
/// Eq implementation for AdjacencyMap.
/// Two graphs are equal if they have the same vertices and edges.
/// Successor arrays are sorted before comparison since order may differ.
// Only compares adjacency (forward edges). The predecessors map is derived —
// if forward edges are equal, predecessors must be too (given correct construction).
pub impl Eq for AdjacencyMap with fn equal(self, other) -> Bool {
  fn maps_equal(
    a : Map[Int32, Array[Int32]],
    b : Map[Int32, Array[Int32]],
  ) -> Bool {
    if a.length() != b.length() {
      return false
    }
    for k, v in a {
      match b.get(k) {
        None => return false
        Some(other_v) => {
          if v.length() != other_v.length() {
            return false
          }
          let sorted_self = v.copy()
          sorted_self.sort()
          let sorted_other = other_v.copy()
          sorted_other.sort()
          for i = 0; i < sorted_self.length(); i = i + 1 {
            if sorted_self[i] != sorted_other[i] {
              return false
            }
          }
        }
      }
    }
    true
  }

  maps_equal(self.adjacency, other.adjacency)
}

///|
/// DirectedGraph trait implementation — delegates to the adjacency map.
pub impl VertexSet for AdjacencyMap with fn vertex_count(self) {
  self.adjacency.length()
}

///|
pub impl VertexSet for AdjacencyMap with fn iter(self) {
  self.adjacency.iter().map(fn(pair) { pair.0 })
}

///|
pub impl Successors for AdjacencyMap with fn successors(self, v) {
  match self.adjacency.get(v) {
    Some(s) => s.iter()
    None => Iter::empty()
  }
}

///|
/// O(1) override — Map key lookup, bypasses the O(V) default scan.
pub impl VertexSet for AdjacencyMap with fn has_vertex(self, v) {
  self.adjacency.contains(v)
}

///|
pub impl DirectedGraph for AdjacencyMap

///|
pub impl Predecessors for AdjacencyMap with fn predecessors(self, v) {
  match self.predecessors.get(v) {
    Some(s) => s.iter()
    None => Iter::empty()
  }
}

///|
pub extend AdjacencyMap with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend AdjacencyMap with Eq::{equal, not_equal}

///|
pub extend AdjacencyMap with Predecessors::{predecessors}

///|
pub extend AdjacencyMap with Show::{output, to_string}

///|
pub extend AdjacencyMap with Successors::{
  bfs_fold,
  dfs_fold,
  each_successor,
  successors,
}

///|
pub extend AdjacencyMap with VertexSet::{
  each_vertex,
  has_vertex,
  iter,
  vertex_count,
}
