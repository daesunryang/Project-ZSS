class_name EnvironmentMoodSettings
extends Environment
## Client-only sky, lighting and optional screen effects for the overcast look.

@export var sun_color: Color = Color(0.88, 0.93, 1.0, 1.0)
@export_range(0.0, 4.0) var sun_energy: float = 0.72
@export_range(0.0, 1.0) var sun_shadow_opacity: float = 0.64


## Apply the configured directional light alongside this Environment resource.
func apply_to_sun(sun: DirectionalLight3D) -> void:
	sun.light_color = sun_color
	sun.light_energy = sun_energy
	sun.shadow_opacity = sun_shadow_opacity
