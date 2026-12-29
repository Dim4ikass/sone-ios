import SwiftUI

/// Original 5x7 lettering. Keep the localized string intact for VoiceOver and for text that needs more room.
struct BlockTitle: View {
    @Environment(\.colorScheme) private var scheme
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    let text: String
    let size: CGFloat

    init(text: String, size: CGFloat) {
        self.text = text
        self.size = size
    }

    var body: some View {
        let height = size * scale
        let fallback = Text(verbatim: text)
            .font(.system(size: height, weight: .bold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        Group {
            if let letters = BlockLetters(text) {
                ViewThatFits(in: .horizontal) {
                    letters.fill(Color.primary)
                        .frame(width: height * CGFloat(letters.columns) / 7, height: height)
                        .shadow(color: scheme == .light ? .white.opacity(0.35) : .black.opacity(0.55),
                                radius: 0, x: 1, y: 2)
                    fallback
                }
            } else {
                fallback
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

private struct BlockLetters: Shape {
    private let glyphs: [[UInt8]]
    let columns: Int

    nonisolated init?(_ text: String) {
        guard !text.isEmpty, text.prefix(41).count <= 40 else { return nil }
        var result: [[UInt8]] = []
        for character in text.uppercased() {
            let code = Self.shared[character] ?? character
            guard let glyph = Self.font[code] else { return nil }
            result.append(glyph)
        }
        guard !result.isEmpty else { return nil }
        glyphs = result
        columns = result.count * 6 - 1
    }

    nonisolated func path(in rect: CGRect) -> Path {
        let unit = rect.height / 7
        var path = Path()
        // Merge adjacent pixels in each row into a single rectangle.
        for (index, glyph) in glyphs.enumerated() {
            for (row, bits) in glyph.enumerated() where bits != 0 {
                var column = 0
                while column < 5 {
                    let start = column
                    while column < 5 && (bits & (16 >> column)) != 0 { column += 1 }
                    if column > start {
                        let x = rect.minX + CGFloat(index * 6 + start) * unit
                        let y = rect.minY + CGFloat(row) * unit
                        path.addRect(CGRect(x: x, y: y, width: CGFloat(column - start) * unit, height: unit))
                    }
                    column += 1
                }
            }
        }
        return path
    }

    nonisolated private static let shared: [Character: Character] = [
        "А":"A", "В":"B", "Е":"E", "К":"K", "М":"M", "Н":"H", "О":"O",
        "Р":"P", "С":"C", "Т":"T", "Х":"X", "–":"-", "—":"-", "’":"'"
    ]

    // Each number is the five-bit mask of one row, top to bottom.
    nonisolated private static let font: [Character: [UInt8]] = [
        "A":[14,17,17,31,17,17,17], "B":[30,17,17,30,17,17,30], "C":[15,16,16,16,16,16,15],
        "D":[30,17,17,17,17,17,30], "E":[31,16,16,30,16,16,31], "F":[31,16,16,30,16,16,16],
        "G":[15,16,16,23,17,17,14], "H":[17,17,17,31,17,17,17], "I":[14,4,4,4,4,4,14],
        "J":[7,2,2,2,2,18,12], "K":[17,18,20,24,20,18,17], "L":[16,16,16,16,16,16,31],
        "M":[17,27,21,21,17,17,17], "N":[17,25,25,21,19,19,17], "O":[14,17,17,17,17,17,14],
        "P":[30,17,17,30,16,16,16], "Q":[14,17,17,17,21,18,13], "R":[30,17,17,30,20,18,17],
        "S":[15,16,16,14,1,1,30], "T":[31,4,4,4,4,4,4], "U":[17,17,17,17,17,17,14],
        "V":[17,17,17,17,17,10,4], "W":[17,17,17,21,21,21,10], "X":[17,17,10,4,10,17,17],
        "Y":[17,17,10,4,4,4,4], "Z":[31,1,2,4,8,16,31],
        "Ä":[10,0,14,17,31,17,17], "Ö":[10,0,14,17,17,17,14], "Ü":[10,0,17,17,17,17,14],
        "Б":[31,16,16,30,17,17,30], "Г":[31,16,16,16,16,16,16], "Д":[6,10,10,10,10,31,17],
        "Ё":[10,0,31,16,30,16,31], "Ж":[21,21,21,14,21,21,21], "З":[30,1,1,14,1,1,30],
        "И":[17,17,19,21,25,17,17], "Й":[10,4,17,19,21,25,17], "Л":[7,9,9,9,9,9,17],
        "П":[31,17,17,17,17,17,17], "У":[17,17,17,15,1,1,14], "Ф":[4,14,21,21,21,14,4],
        "Ц":[18,18,18,18,18,31,1], "Ч":[17,17,17,15,1,1,1], "Ш":[21,21,21,21,21,21,31],
        "Щ":[21,21,21,21,21,31,1], "Ъ":[24,8,8,14,9,9,14], "Ы":[17,17,17,29,21,21,29],
        "Ь":[16,16,16,30,17,17,30], "Э":[14,17,1,7,1,17,14], "Ю":[18,21,21,29,21,21,18],
        "Я":[15,17,17,15,5,9,17],
        "0":[14,17,19,21,25,17,14], "1":[4,12,4,4,4,4,14], "2":[14,17,1,2,4,8,31],
        "3":[30,1,1,14,1,1,30], "4":[2,6,10,18,31,2,2], "5":[31,16,16,30,1,1,30],
        "6":[14,16,16,30,17,17,14], "7":[31,1,2,4,8,8,8], "8":[14,17,17,14,17,17,14],
        "9":[14,17,17,15,1,1,14], " ":[0,0,0,0,0,0,0], "-":[0,0,0,31,0,0,0],
        ",":[0,0,0,0,0,4,8], ".":[0,0,0,0,0,0,4], ":":[0,4,4,0,4,4,0],
        "!":[4,4,4,4,4,0,4], "+":[0,4,4,31,4,4,0], "'":[4,4,8,0,0,0,0],
        "&":[12,18,18,12,21,18,13], "/":[1,1,2,4,8,16,16]
    ]
}
