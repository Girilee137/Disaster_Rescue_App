class NavNode {
  final String id, zone;
  final double x, y, z;
  final bool isExit;
  NavNode(this.id, this.zone, this.x, this.y, this.z, this.isExit);
  factory NavNode.fromJson(Map<String, dynamic> n) {
    final p = n['pos'] as List;
    return NavNode(n['id'] as String, (n['zone'] ?? n['id']) as String, (p[0] as num).toDouble(),
        (p[1] as num).toDouble(), (p[2] as num).toDouble(), n['is_exit'] == true);
  }
}

class NavEdge {
  final String from, to;
  final double weight;
  final bool blocked;
  NavEdge(this.from, this.to, this.weight, this.blocked);
}

class Floor {
  final List<NavNode> nodes;
  final List<NavEdge> edges;
  Floor(this.nodes, this.edges);
  factory Floor.fromJson(Map<String, dynamic> j) {
    final g = j['navigation_graph'] as Map<String, dynamic>;
    return Floor(
      (g['nodes'] as List).map((n) => NavNode.fromJson(n as Map<String, dynamic>)).toList(),
      (g['edges'] as List)
          .map((e) => NavEdge(e['from'] as String, e['to'] as String, (e['weight'] as num).toDouble(), e['blocked'] == true))
          .toList(),
    );
  }
}

class Hazard {
  final double smoke;
  final bool flame;
  final String level;
  final bool humanPresence;
  final int peopleCount;
  final double targetDistanceCm;

  Hazard(
    this.smoke,
    this.flame,
    this.level, {
    this.humanPresence = false,
    this.peopleCount = 0,
    this.targetDistanceCm = 0.0,
  });
}

class RouteResult {
  final List<String> path;
  final double cost;
  RouteResult(this.path, this.cost);
}

// Flame = +500 (avoid unless no other way), smoke adds ppm * 0.1
double penalty(NavNode n, Map<String, Hazard> hz) {
  final h = hz[n.zone];
  if (h == null) return 0;
  return (h.flame ? 500 : 0) + (h.smoke > 100 ? h.smoke * 0.1 : 0);
}

// Dijkstra over the navigation graph; works fully offline on the phone.
RouteResult findPath(Floor f, Map<String, Hazard> hz, String start, List<String> targets) {
  final nodes = {for (final n in f.nodes) n.id: n};
  if (!nodes.containsKey(start)) return RouteResult([], double.infinity);
  final adj = <String, List<MapEntry<String, double>>>{for (final n in f.nodes) n.id: []};
  for (final e in f.edges) {
    if (e.blocked) continue;
    adj[e.from]?.add(MapEntry(e.to, e.weight));
    adj[e.to]?.add(MapEntry(e.from, e.weight));
  }
  final dist = {for (final k in nodes.keys) k: double.infinity};
  final prev = <String, String>{};
  final todo = nodes.keys.toSet();
  dist[start] = 0;
  String? end;
  while (todo.isNotEmpty) {
    String? cur;
    for (final k in todo) {
      if (cur == null || dist[k]! < dist[cur]!) cur = k;
    }
    if (cur == null || dist[cur] == double.infinity) break;
    todo.remove(cur);
    if (targets.contains(cur)) {
      end = cur;
      break;
    }
    for (final nb in adj[cur]!) {
      final alt = dist[cur]! + nb.value + penalty(nodes[nb.key]!, hz);
      if (alt < dist[nb.key]!) {
        dist[nb.key] = alt;
        prev[nb.key] = cur;
      }
    }
  }
  if (end == null) return RouteResult([], double.infinity);
  final path = <String>[];
  String? s = end;
  while (s != null) {
    path.insert(0, s);
    s = prev[s];
  }
  return RouteResult(path, dist[end]!);
}
