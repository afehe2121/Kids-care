# Targeted engineering review

## Preserve behavior first (standards 2 and 6)

- Screen files combine layout, data queries and writes. `parent.dart` and `mgmt.dart` are the strongest candidates for extracting typed task and child data and splitting forms from lists. Keep current routes, task ordering, repeat behavior, guardians and RTL labels unchanged. Keep Supabase policies as the permission boundary.
- Add tests for pairing, revocation, schedule rollover, point caps and task materialization before moving shared logic. Existing widget tests cover the study flow and habit controls. Validate actual Android notification delivery separately.

## Reduce repeated work (standard 5)

- Parent and child home and parent detail refresh every 20 seconds. Both parent views create fresh futures in `build`; parent detail starts a materialization RPC and then six reads. Routes covered by another screen can keep polling. First stabilize futures and single-flight refreshes, then pause offscreen polling and compare request counts and frame timings. Keep explicit refresh and resume behavior while measuring.
- Parent home called the Android reminder scheduler from the widget builder, and the scheduler used `cancelAll`. It could cancel the one-minute bell test during a regular refresh. The scheduler now serializes syncs, leaves diagnostic IDs alone and skips unchanged plans. A method-channel regression test checks these cases. Actual device delivery is not yet verified.
- The study timer keeps its ticks inside the timer card, rather than repainting the full child home each second.

No wide refactor was done. First capture a request and frame baseline with seeded families, then ship small changes with tests and the same screen behavior.
