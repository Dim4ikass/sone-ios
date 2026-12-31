import Foundation

@MainActor
func testStudioQueue(_ one: Track, _ two: Track) {
    var queue = PlaybackQueue()
    check(StudioQueuePlan(queue).upcoming.isEmpty, "Studio: empty queue")
    queue.start([one, two, one, one, two], at: 1)
    let plan = StudioQueuePlan(queue)
    let rows = StudioQueuePlan.entries(in: queue, from: 0)
    check(rows.map(\.place) == [0, 1, 2, 3, 4] && Set(rows.map(\.id)).count == 5,
          "full queue: history and upcoming duplicates have distinct identities")
    check(rows.map(\.removable) == [true, false, true, true, false] && rows[0].copies == 3,
          "full queue: protect every active copy and count removals across history")
    var refreshed = queue
    refreshed.show(covers: [one.id: "replacement"])
    check(StudioQueueKey(refreshed) == plan.key && rows[0].refreshed(in: refreshed).track.coverURL == "replacement",
          "full queue: repaired artwork appears without rebuilding the row order")
    refreshed.move(to: 2)
    check(StudioQueueKey(refreshed).layout == plan.key.layout && StudioQueueKey(refreshed) != plan.key &&
          !rows[0].refreshed(in: refreshed).removable && rows[1].refreshed(in: refreshed).removable,
          "full queue: moving the playhead protects all new active copies without rebuilding rows")
    var moved = queue
    moved.move(from: IndexSet(integer: rows[0].place), to: plan.key.current + 1)
    check(moved.index == 0 && moved.playingOrder == [two, one, one, one, two],
          "full queue: play next from history moves only the chosen occurrence")
    check(!rows[0].canRemove(from: moved, key: plan.key),
          "full queue: stale removal confirmation cannot delete moved songs")
    check(plan.upcoming.map(\.place) == [2, 3, 4], "Studio: only songs after the current entry")
    check(Set(plan.upcoming.map(\.id)).count == 3, "Studio: stable, distinct row identities")
    let row = plan.upcoming[0]
    check(row.copies == 3 && plan.canRemove(row, from: queue), "Studio: explain history and upcoming removal")
    check(!plan.canRemove(plan.upcoming[2], from: queue), "Studio: also protect duplicates of the active song")
    check(plan.move(IndexSet(integer: 0), to: 4, in: queue) == nil, "Studio: reject out of range move")
    if let (places, destination) = plan.move(IndexSet(integer: 2), to: 0, in: queue) {
        queue.move(from: places, to: destination)
    }
    check(queue.index == 1 && queue.playingOrder.map(\.id) == [one.id, two.id, two.id, one.id, one.id],
          "Studio: moving next respects history and moves only one occurrence")
    check(!plan.canRemove(row, from: queue), "Studio: reject old removal after move")
    let updated = StudioQueuePlan(queue)
    queue.apply([0, 1, 4, 3, 2])
    check(updated.move(IndexSet(integer: 1), to: 0, in: queue) == nil, "Studio: reject stale smart shuffle")
    let current = StudioQueuePlan(queue)
    queue.move(to: 2)
    check(!current.canRemove(current.upcoming[0], from: queue), "Studio: guard auto-advance during confirmation")
    queue.removeOthers()
    check(StudioQueuePlan(queue).upcoming.isEmpty && queue.current?.id == one.id,
          "Studio: clearing leaves the active track")
}
