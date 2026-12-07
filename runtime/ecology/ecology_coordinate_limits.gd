extends RefCounted
## Absolute world-coordinate envelope used by serialized skill proofs.
## The prior 6240 = 192*32 + 96 represented the former map, not a
## combat range or allowed movement. The formal world is 384 by 288.
## Existing per-operation movement, reach, direction, energy and
## actual world/terrain checks remain independent and unchanged.
const FORMAL_WIDTH:=384
const FORMAL_HEIGHT:=288
const CELL_PX:=32
const PROOF_MARGIN_PX:=96
const MAX_COORD:=FORMAL_WIDTH*CELL_PX+PROOF_MARGIN_PX
