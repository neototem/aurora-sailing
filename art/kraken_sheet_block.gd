extends RefCounted
## Replacement for the two large sheet-block placeholders on each gaff rig.
## Keep the existing moving pivot and its public MeshInstance3D type. Godot's
## imported mesh/materials are shared by all four instances.
const ASSET: PackedScene = preload("res://art/kraken_sheet_block.glb")

static func mount(parent: Node3D, eye_to_deck: bool) -> MeshInstance3D:
    var pivot := MeshInstance3D.new()
    pivot.name = "Lower sheet block" if eye_to_deck else "Upper sheet block"
    var detail := ASSET.instantiate() as Node3D
    if eye_to_deck:
        detail.rotation.x = PI
    pivot.add_child(detail)
    parent.add_child(pivot)
    return pivot
