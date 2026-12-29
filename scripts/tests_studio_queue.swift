import Foundation

@MainActor
func testStudioQueue(_ one: Track, _ two: Track) {
    var queue = PlaybackQueue()
    check(StudioQueuePlan(queue).upcoming.isEmpty, "Studio: empty queue")
    queue.start([one, two, one, one, two], at: 1)
    let plan = StudioQueuePlan(queue)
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
