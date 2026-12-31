import UIKit

/// What `WallpaperView` shows. Pictures are finished here, so that drawing them costs nothing.
struct WallpaperLook: Equatable {
    enum Content {
        case picture(UIImage)
        /// The user's photo. The view shows the part that was chosen, see `WallpaperCrop`.
        case photo(UIImage)
        case scene(WallpaperScene)
        case color(RGB)
    }

    /// Changes with every new look and starts the cross-fade.
    let id: Int
    let content: Content
    /// Belongs to a new design and arrives with it, below the pictures of `DesignSwitch`.
    var isOfDesign = false

    static func == (left: WallpaperLook, right: WallpaperLook) -> Bool { left.id == right.id }
}

/// Paints the wallpaper away from the main thread: softens its grain and, on request, repaints it in the colors of a
/// cover. The picture itself stays recognizable, no gradient ever covers it.
actor WallpaperPainter {
    struct Request {
        let wallpaper: Wallpaper
        let photo: WallpaperPhoto?
        let isDark: Bool
        let smoothing: WallpaperSmoothing
        /// Nil keeps the own colors of the wallpaper.
        let tones: CoverTones?
    }

    /// Brightness of the last picture, already softened. A new cover then only needs a new table of colors.
    private struct Relief {
        let key: String
        let plane: PixelPlane
        let levels: BrightnessLevels
    }

    private var relief: Relief?
    // At most one bundled wallpaper is retained while its gallery preview is on screen.
    private var prepared: (wallpaper: Wallpaper, isDark: Bool, content: WallpaperLook.Content)?

    func prepare(_ wallpaper: Wallpaper?, isDark: Bool) {
        guard !Task.isCancelled else { return }
        prepared = nil
        guard let wallpaper, wallpaper != .photo, !wallpaper.isDrawn else { return }
        let content = paint(Request(wallpaper: wallpaper, photo: nil, isDark: isDark, smoothing: .off, tones: nil))
        if !Task.isCancelled { prepared = (wallpaper, isDark, content) }
    }

    /// Enough for the largest iPhone screen. The photos of some designs may be larger.
    private static let longSide: CGFloat = 2800

    func paint(_ request: Request) -> WallpaperLook.Content {
        let (wallpaper, isDark) = (request.wallpaper, request.isDark)
        if let prepared, prepared.wallpaper == wallpaper, prepared.isDark == isDark,
           request.tones == nil, request.smoothing == .off {
            self.prepared = nil
            return prepared.content
        }
        let curve = request.tones.map { ToneCurve($0, isDark: isDark) }
        if let scene = wallpaper.scene(isDark: isDark) {
            return .scene(curve.map { scene.repainted($0) } ?? scene)
        }
        let key = key(of: request)
        if let curve, let relief, relief.key == key, !Task.isCancelled,
           let image = recolor(relief, curve, request) {
            return wallpaper == .photo ? .photo(image) : .picture(image)
        }
        guard let image = picture(for: request) else {
            let color = curve?.color(at: ToneTable.middle(isDark: isDark)).rgb ?? Wallpaper.plainColor(isDark: isDark)
            return .color(color)
        }
        let result: UIImage?
        if let curve {
            result = repaint(image, key: key, curve: curve, request: request)
        } else {
            result = soften(image, request: request)
        }
        let finished = result ?? image
        return wallpaper == .photo ? .photo(finished) : .picture(finished)
    }

    private func picture(for request: Request) -> UIImage? {
        if request.wallpaper == .photo { return request.photo?.image }
        let image = request.wallpaper.picture(isDark: request.isDark).flatMap { UIImage(contentsOfFile: $0.path) }
        return request.wallpaper.needsTone ? image?.downscaled(toLongSide: Self.longSide) : image
    }

    private func key(of request: Request) -> String {
        let name = request.photo.map { request.wallpaper == .photo ? $0.id.uuidString : "" } ?? ""
        return "\(request.wallpaper.rawValue) \(name) \(request.isDark) \(request.smoothing.rawValue)"
    }

    // MARK: - Colors of the cover

    private func repaint(_ image: UIImage, key: String, curve: ToneCurve, request: Request) -> UIImage? {
        if relief?.key != key {
            relief = nil
            guard let source = Bitmap(image), let small = Bitmap(image, size: (96, 54)) else { return nil }
            var plane = source.brightness()
            plane.soften(spread: request.smoothing.spread * Double(max(source.width, source.height)))
            relief = Relief(key: key, plane: plane, levels: BrightnessLevels(pixels: small.bytes))
        }
        guard let relief, !Task.isCancelled else { return nil }
        return recolor(relief, curve, request)
    }

    private func recolor(_ relief: Relief, _ curve: ToneCurve, _ request: Request) -> UIImage? {
        let table = ToneTable(curve, levels: relief.levels, isDark: request.isDark, wallpaper: request.wallpaper)
        return Bitmap(relief.plane, colors: table).image
    }

    // MARK: - Own colors

    private func soften(_ image: UIImage, request: Request) -> UIImage? {
        guard !Task.isCancelled else { return nil }
        let tone: WallpaperPhoto.Tone?
        if request.wallpaper == .photo {
            tone = request.photo?.tone(isDark: request.isDark)
        } else {
            tone = request.wallpaper.needsTone ? WallpaperPhoto.Tone(of: image, wallpaper: request.wallpaper, isDark: request.isDark) : nil
        }
        // Decoded here, otherwise the main thread would do it in the first frame.
        guard request.smoothing != .off || tone != nil else { return image.preparingForDisplay() }
        guard let source = Bitmap(image) else { return nil }
        let spread = request.smoothing.spread * Double(max(source.width, source.height))
        var planes: [PixelPlane] = []
        for index in 0..<3 {
            guard !Task.isCancelled else { return nil }
            var plane = source.channel(index)
            plane.soften(spread: spread)
            planes.append(plane)
        }
        guard !Task.isCancelled else { return nil }
        return Bitmap(planes, tone: tone).image
    }
}

/// Pixels in memory, 8 bits each for red, green, blue and an unused fourth channel.
private struct Bitmap {
    let width: Int
    let height: Int
    private(set) var bytes: [UInt8]

    private init(width: Int, height: Int) {
        self.width = width
        self.height = height
        bytes = [UInt8](repeating: 255, count: width * height * 4)
    }

    /// Draws the picture, on request into another size.
    init?(_ image: UIImage, size: (width: Int, height: Int)? = nil) {
        guard let source = image.cgImage else { return nil }
        self.init(width: size?.width ?? source.width, height: size?.height ?? source.height)
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        let isDrawn: Void? = withContext { context in
            context.interpolationQuality = .high
            context.draw(source, in: rect)
        }
        guard isDrawn != nil else { return nil }
    }

    /// Three softened channels. `tone` makes a photo a little darker or brighter, so that text stays readable.
    init(_ planes: [PixelPlane], tone: WallpaperPhoto.Tone?) {
        self.init(width: planes[0].width, height: planes[0].height)
        let table = (0...255).map { index -> UInt16 in
            let level = Double(index) / 255
            let adjusted = tone?.apply(level) ?? level
            return UInt16((adjusted.clamped(to: 0...1) * 65535).rounded())
        }
        for (channel, plane) in planes.enumerated() {
            fill { offset, place, bytes in
                let value = plane.values[place]
                // Between two entries of the table lies a straight line.
                let (index, rest) = (Int(value >> 8), Int32(value & 255))
                let (low, high) = (Int32(table[index]), Int32(table[min(255, index + 1)]))
                bytes[offset + channel] = wallpaperByte(UInt16(low + (high - low) * rest / 256))
            }
        }
    }

    /// Every brightness gets its color from the table.
    init(_ plane: PixelPlane, colors: ToneTable) {
        self.init(width: plane.width, height: plane.height)
        plane.values.withUnsafeBufferPointer { values in
            colors.values.withUnsafeBufferPointer { colors in
                fill { offset, place, bytes in
                    let index = Int(values[place] >> 4) * 3
                    bytes[offset] = wallpaperByte(colors[index])
                    bytes[offset + 1] = wallpaperByte(colors[index + 1])
                    bytes[offset + 2] = wallpaperByte(colors[index + 2])
                }
            }
        }
    }

    var image: UIImage? {
        var copy = self
        return copy.withContext { $0.makeImage() }?.map { UIImage(cgImage: $0) }
    }

    func channel(_ index: Int) -> PixelPlane {
        plane { bytes, offset in UInt16(bytes[offset + index]) &* 257 }
    }

    func brightness() -> PixelPlane {
        // The weights add up to 65792, so white becomes 65535.
        plane { bytes, offset in
            let sum = UInt32(bytes[offset]) &* 13987 &+ UInt32(bytes[offset + 1]) &* 47054
                &+ UInt32(bytes[offset + 2]) &* 4751
            return UInt16(truncatingIfNeeded: sum >> 8)
        }
    }

    // MARK: - Loops

    @inline(__always)
    private func plane(_ value: (UnsafeBufferPointer<UInt8>, Int) -> UInt16) -> PixelPlane {
        let count = width * height
        let values = [UInt16](unsafeUninitializedCapacity: count) { values, initialized in
            bytes.withUnsafeBufferPointer { bytes in
                for place in 0..<count { values.initializeElement(at: place, to: value(bytes, place * 4)) }
            }
            initialized = count
        }
        return PixelPlane(width: width, height: height, values: values)
    }

    @inline(__always)
    private mutating func fill(_ body: (Int, Int, UnsafeMutableBufferPointer<UInt8>) -> Void) {
        let count = width * height
        bytes.withUnsafeMutableBufferPointer { bytes in
            for place in 0..<count { body(place * 4, place, bytes) }
        }
    }

    private mutating func withContext<Result>(_ body: (CGContext) -> Result) -> Result? {
        let (width, height) = (width, height)
        return bytes.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ).map(body)
        }
    }
}
