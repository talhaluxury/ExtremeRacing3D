class_name TexLib
extends RefCounted
## Optional photo textures (CC0, e.g. from ambientCG), stored by tools/add_textures.sh as
##   assets/textures/<kind>/color.jpg  (+ normal.jpg, rough.jpg)
##   assets/textures/sky/sky.hdr|exr|jpg|png
## Kinds: asphalt, grass, rock, ground. Everything falls back to the built-in
## generated look when a file is missing, so the game works without them.

const DIR := "res://assets/textures/"


static func has(kind: String) -> bool:
    return ResourceLoader.exists(DIR + kind + "/color.jpg")


static func _tex(path: String) -> Texture2D:
    if ResourceLoader.exists(path):
        return load(path) as Texture2D
    return null


## Material from a texture set. `scale` is uv1 repeat; with triplanar it is
## repeats per metre in world space (no UVs needed, good for mountains).
static func material(kind: String, tint: Color, scale: float, triplanar: bool = false) -> StandardMaterial3D:
    var color := _tex(DIR + kind + "/color.jpg")
    if color == null:
        return null
    var m := StandardMaterial3D.new()
    m.albedo_texture = color
    m.albedo_color = tint
    var nrm := _tex(DIR + kind + "/normal.jpg")
    if nrm != null:
        m.normal_enabled = true
        m.normal_texture = nrm
        m.normal_scale = 0.8
    var rgh := _tex(DIR + kind + "/rough.jpg")
    if rgh != null:
        m.roughness_texture = rgh
        m.roughness = 1.0
    else:
        m.roughness = 0.9
    m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
    if triplanar:
        m.uv1_triplanar = true
        m.uv1_world_triplanar = true
        m.uv1_scale = Vector3.ONE * scale
    else:
        m.uv1_scale = Vector3(scale, scale, 1.0)
    return m


static func sky_texture() -> Texture2D:
    for ext: String in ["hdr", "exr", "jpg", "png"]:
        var t := _tex(DIR + "sky/sky." + ext)
        if t != null:
            return t
    return null
