extends NavigationRegion3D
## Where there is room to drive. Bots walk by one map and steer by this one, which keeps well clear of walls and
## boulders and off anything steep.

const NAME := "VehicleRoutes"
## Room for a truck, and a little over.
const CLEARANCE := 2.0

var map: RID

static func bake(arena: Node3D, source: NavigationMeshSourceGeometryData3D) -> void:
	var mesh := NavigationMesh.new()
	mesh.cell_size = .5
	mesh.cell_height = .25
	mesh.agent_radius = CLEARANCE
	mesh.agent_height = 2.5
	mesh.agent_max_climb = .5
	mesh.agent_max_slope = 34.0
	mesh.edge_max_error = 1.5
	mesh.region_min_size = 24.0
	NavigationServer3D.bake_from_source_geometry_data(mesh,source)
	var roads := new()
	roads.name = NAME
	roads.navigation_mesh = mesh
	arena.add_child(roads)

func _enter_tree() -> void:
	map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(map,navigation_mesh.cell_size)
	NavigationServer3D.map_set_cell_height(map,navigation_mesh.cell_height)
	NavigationServer3D.map_set_active(map,true)
	set_navigation_map(map)

func _exit_tree() -> void:
	NavigationServer3D.free_rid(map)

func ready_to_use() -> bool:
	return NavigationServer3D.map_get_iteration_id(map) > 0

func way(from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(map,from,to,true)

func nearest(at: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(map,at)
