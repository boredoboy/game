class_name NavigationWaypoints
extends Node
## Граф навигации по контрольным точкам мира (двор -> подъезд -> лестницы -> квартира -> крыша).
## Дейкстра по соседям; Сэм и инженер идут по точному маршруту даже там, где runtime-bake
## NavigationMesh недоступен или дорог. Узел NavigationAgent3D у агентов синхронизируется
## с той же целью для отладки и будущего bake-меша в редакторе.

var points: Dictionary = {} # int -> Vector3
var adjacency: Dictionary = {} # int -> Array[int]


func register_point(point_id: int, pos: Vector3) -> void:
    points[point_id] = pos
    if not adjacency.has(point_id):
        adjacency[point_id] = []


func connect_points(a: int, b: int) -> void:
    if not points.has(a) or not points.has(b):
        return
    var list_a: Array = adjacency[a]
    var list_b: Array = adjacency[b]
    if not list_a.has(b):
        list_a.append(b)
    if not list_b.has(a):
        list_b.append(a)
    adjacency[a] = list_a
    adjacency[b] = list_b


func nearest_point(pos: Vector3) -> int:
    var best_id := -1
    var best_dist := INF
    for key in points.keys():
        var pid := int(key)
        var d := (points[pid] as Vector3).distance_to(pos)
        if d < best_dist:
            best_dist = d
            best_id = pid
    return best_id


func get_point(point_id: int) -> Vector3:
    if points.has(point_id):
        return points[point_id]
    return Vector3.ZERO


func find_path(from_pos: Vector3, to_pos: Vector3) -> Array[Vector3]:
    ## Строит маршрут: ближайший узел -> ... -> ближайший к цели узел -> сама цель.
    var result: Array[Vector3] = []
    if points.is_empty():
        result.append(to_pos)
        return result
    var start_id := nearest_point(from_pos)
    var goal_id := nearest_point(to_pos)
    if start_id < 0 or goal_id < 0:
        result.append(to_pos)
        return result
    var dist: Dictionary = {}
    var prev: Dictionary = {}
    var visited: Dictionary = {}
    for key in points.keys():
        dist[int(key)] = INF
    dist[start_id] = 0.0
    while true:
        var current := -1
        var current_dist := INF
        for key in points.keys():
            var pid := int(key)
            if not bool(visited.get(pid, false)) and float(dist[pid]) < current_dist:
                current_dist = float(dist[pid])
                current = pid
        if current < 0:
            break
        if current == goal_id:
            break
        visited[current] = true
        var neighbours: Array = adjacency.get(current, [])
        var current_pos: Vector3 = points[current]
        for nb in neighbours:
            var nid := int(nb)
            if not points.has(nid):
                continue
            var nd := current_dist + current_pos.distance_to(points[nid])
            if nd < float(dist.get(nid, INF)):
                dist[nid] = nd
                prev[nid] = current
    if float(dist.get(goal_id, INF)) >= INF:
        result.append(to_pos)
        return result
    var chain: Array[int] = []
    var cursor := goal_id
    var guard := 0
    while cursor != start_id and guard < 10000:
        chain.append(cursor)
        if not prev.has(cursor):
            break
        cursor = int(prev[cursor])
        guard += 1
    chain.append(start_id)
    chain.reverse()
    for pid in chain:
        var p: Vector3 = points[pid]
        if p.distance_to(from_pos) > 0.35:
            result.append(p)
    if result.is_empty() or result[result.size() - 1].distance_to(to_pos) > 0.35:
        result.append(to_pos)
    return result


func get_debug_text(pos: Vector3) -> String:
    var pid := nearest_point(pos)
    return "Навигация: узел %d, точек %d" % [pid, points.size()]
