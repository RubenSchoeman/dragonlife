class_name FarmPlot
extends RefCounted
## One square field plot round a farm's yard, lying on the terrain (no
## terrace). Laid out by FarmSites.plots_of from the farm and the terrain
## shape, the same on every machine; its crop and stage are server state
## (Phase 26), saved by its index. See docs/design/farms.md.

## Index among its farm's plots (the key of its state in saves and sync).
var index := 0
## Middle in the farm's own frame (x, z; y 0) and in the world (y on the
## ground there).
var local := Vector3.ZERO
var centre := Vector3.ZERO
## Side (m), and how much its ground rises over it (m).
var size := 8.0
var rise := 0.0
## Ring round the yard it lies in (1 = next to the yard's terrace).
var ring := 1
