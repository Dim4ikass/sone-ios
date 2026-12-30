import Foundation

/// Opt in with SONE_IMPORT_SCALE=1. The requested XML never leaves this process as identifiable data.
func testImportScale() async throws {
    let environment = ProcessInfo.processInfo.environment
    guard environment["SONE_IMPORT_SCALE"] == "1" else { return }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("sone-database-tests-scale-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    func line(_ number: Int) -> SongLine {
        SongLine(artist: "Fixture", title: "Track \(number)", duration: 200)
    }
    func measure(_ tag: String, _ input: MusicTransfer) async throws {
        let folder = root.appendingPathComponent(tag)
        for run in 1...2 {
            let start = Date()
            let database = LibraryDatabase(folder: folder)
            let job = try await database.enqueueImport(input, id: UUID(), kind: .profile)
            let result = try await BulkImport.process(job, in: database, find: { line in
                OnlineTrack(site: .deezer, id: String(line.title.dropFirst(6)), page: "https://example.invalid/",
                    title: line.title, artist: line.artist, album: "", duration: line.duration, cover: nil)
            })
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            let progress = result.progress
            print("SCALE \(tag) run=\(run) n=\(progress.done) ms=\(ms) calls=\(result.searches) hits=\(result.cacheHits)")
            check(progress.done == job.progress.total && progress.phase == .completed && progress.missing == 0,
                  "scale: all entries \(tag) run \(run)")
            if run == 2 { check(result.searches == 0, "scale: repeat without requests \(tag)") }
        }
    }
    for count in [100, 1000, 10000, 50000, 100000] {
        let names = (0..<count).map { line(1 + $0 % (count * 4 / 5)) }
        try await measure(String(count), MusicTransfer(name: "Fixture", lists: [.init(title: "List", key: "p", names: names)]))
    }
    guard let path = environment["SONE_IMPORT_XML"] else { return }
    let start = Date()
    let source = try MusicTransfer.apple(Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe))
    let ms = Int(Date().timeIntervalSince(start) * 1000)
    var keys: [SongLine: Int] = [:]
    var transfer = MusicTransfer(name: "Fixture")
    for (index, group) in source.lists.enumerated() {
        let names = group.names.map { original in
            let key = SongLine(artist: original.artist.lowercased(), title: original.title.lowercased(), duration: original.duration)
            if let number = keys[key] { return line(number) }
            let number = keys.count + 1
            keys[key] = number
            return line(number)
        }
        transfer.lists.append(.init(title: "Set \(index)", key: group.key == nil ? nil : "p\(index)", names: names))
    }
    print("SCALE XML parse_ms=\(ms) groups=\(source.lists.count) unique=\(keys.count)")
    try await measure("XML", transfer)
}
