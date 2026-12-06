class_name Layers
extends RefCounted
## Physics layer bitmasks (see [layer_names] in project.godot).

const WORLD := 1          # layer 1: static geometry, door leaves
const PLAYER := 2         # layer 2: player body
const INTERACTABLE := 4   # layer 3: anything the interaction ray may hit

const WORLD_AND_INTERACTABLE := WORLD | INTERACTABLE
