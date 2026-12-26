extends RefCounted
## Video settings. Presets trade scenery for frame rate; armour colours, map geometry and
## distance fog are the same in all of them. Competitive is also the clearest, so speed never costs visibility.

const PRESETS := ["Competitive", "Balanced", "High", "Cinematic"]
const DEFAULT := "High"
const AMBIENT_FX := "ambient_fx"
const LEVEL := {
	"Competitive": {"msaa": Viewport.MSAA_2X, "fxaa": false, "ssao": false, "ssil": false, "ssr": false, "volumetric": false, "shadow": 2048, "soft": 1, "motes": false, "glow": false},
	"Balanced": {"msaa": Viewport.MSAA_4X, "fxaa": false, "ssao": true, "ssil": false, "ssr": false, "volumetric": false, "shadow": 4096, "soft": 2, "motes": true, "glow": true},
	"High": {"msaa": Viewport.MSAA_4X, "fxaa": true, "ssao": true, "ssil": false, "ssr": false, "volumetric": true, "shadow": 4096, "soft": 3, "motes": true, "glow": true},
	"Cinematic": {"msaa": Viewport.MSAA_4X, "fxaa": true, "ssao": true, "ssil": true, "ssr": true, "volumetric": true, "shadow": 8192, "soft": 4, "motes": true, "glow": true},
}
const WINDOWS := ["Windowed", "Borderless", "Exclusive"]
const FRAME_CAPS := [0, 60, 120, 144, 165, 240, 360]

static var preset := DEFAULT
static var _env: WeakRef
static var _sun: WeakRef

static func ambient_fx() -> bool:
	return LEVEL[preset].motes

## A map hands over its environment and sun here so presets can be changed mid-match.
static func adopt(env: Environment, sun: DirectionalLight3D) -> void:
	_env = weakref(env)
	_sun = weakref(sun)
	_dress()

static func _dress() -> void:
	var level: Dictionary = LEVEL[preset]
	# Screen-space lighting and volumetrics need Forward+. The OpenGL fallback simply goes without.
	var full := RenderingServer.get_current_rendering_method() == "forward_plus"
	var env: Environment = _env.get_ref() if _env else null
	if env:
		env.glow_enabled = level.glow
		env.ssao_enabled = level.ssao and full
		env.ssil_enabled = level.ssil and full
		env.ssr_enabled = level.ssr and full
		env.volumetric_fog_enabled = level.volumetric and full
	var sun: DirectionalLight3D = _sun.get_ref() if _sun else null
	if sun:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if preset == "Competitive" else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS

static func choose(id: String, viewport: Viewport) -> void:
	preset = id if LEVEL.has(id) else DEFAULT
	var level: Dictionary = LEVEL[preset]
	viewport.msaa_3d = level.msaa
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if level.fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.use_debanding = true
	viewport.anisotropic_filtering_level = Viewport.ANISOTROPY_8X
	viewport.positional_shadow_atlas_size = level.shadow / 2
	RenderingServer.directional_shadow_atlas_set_size(level.shadow, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(level.soft)
	RenderingServer.positional_soft_shadow_filter_set_quality(level.soft)
	_dress()
	for node in viewport.get_tree().get_nodes_in_group(AMBIENT_FX):
		node.visible = level.motes

## Applies everything saved in the [video] section of controls.cfg.
static func restore(config: ConfigFile, viewport: Viewport) -> void:
	choose(str(config.get_value("video", "preset", DEFAULT)), viewport)
	render_scale(float(config.get_value("video", "scale", 100.0)), viewport)
	frame_cap(int(config.get_value("video", "cap", 0)))
	if DisplayServer.get_name() == "headless": return
	vsync(bool(config.get_value("video", "vsync", true)))
	if config.has_section_key("video", "window"): window(str(config.get_value("video", "window")))

static func render_scale(percent: float, viewport: Viewport) -> void:
	viewport.scaling_3d_scale = clampf(percent, 50.0, 100.0) / 100.0
	var full := RenderingServer.get_current_rendering_method() == "forward_plus"
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if full and percent < 100.0 else Viewport.SCALING_3D_MODE_BILINEAR

static func frame_cap(limit: int) -> void:
	Engine.max_fps = maxi(limit, 0)

static func vsync(on: bool) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if on else DisplayServer.VSYNC_DISABLED)

static func window(id: String) -> void:
	match id:
		"Borderless": DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		"Exclusive": DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		_: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
