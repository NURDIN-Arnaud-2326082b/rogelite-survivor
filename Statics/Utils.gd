extends Object 
class_name Utils

const DEBUG_LOGS := false  # Mettre à true pour voir les messages de debug dans la console

const DIRECTIONS_4 = {
    "Up": Vector2.UP,
    "Down": Vector2.DOWN,
    "Left": Vector2.LEFT,
    "Right": Vector2.RIGHT
}

static func get_adjacents_cells(cell: Vector2) -> Array:
    var adjacents = []
    for direction in DIRECTIONS_4.values():
        adjacents.append(cell + direction)
    return adjacents

# Comme print(), mais seulement si DEBUG_LOGS est activé
static func debug_log(...args: Array) -> void:
    if DEBUG_LOGS:
        print("".join(args.map(func(arg): return str(arg))))
