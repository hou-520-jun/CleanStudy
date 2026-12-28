import Foundation

/// Reconstructs natural reading paragraphs from raw OCR text blocks.
public enum ParagraphMerger {
    /// Sorts Vision normalized bounding boxes top-to-bottom (y descending, x ascending)
    /// and merges consecutive lines whose vertical gap is within `1.35 * averageHeight`.
    public static func merge(blocks: [OCRBlock]) -> [String] {
        let cleaned = blocks
            .map { block in
                OCRBlock(
                    text: block.text.trimmingCharacters(in: .whitespacesAndNewlines),
                    boundingBox: block.boundingBox,
                    confidence: block.confidence
                )
            }
            .filter { !$0.text.isEmpty }

        guard !cleaned.isEmpty else { return [] }

        let sorted = cleaned.sorted { lhs, rhs in
            let yDiff = abs(lhs.boundingBox.y - rhs.boundingBox.y)
            let lineThreshold = max(0.008, min(lhs.boundingBox.height, rhs.boundingBox.height) * 0.5)
            if yDiff > lineThreshold {
                // Vision origin is bottom-left, so higher y appears higher on screen.
                return lhs.boundingBox.y > rhs.boundingBox.y
            }
            return lhs.boundingBox.x < rhs.boundingBox.x
        }

        let avgHeight = max(
            0.012,
            sorted.reduce(0.0) { $0 + max($1.boundingBox.height, 0.012) } / Double(sorted.count)
        )
        let maxVerticalGap = avgHeight * 1.35

        var paragraphs: [String] = []
        var currentLines: [String] = [sorted[0].text]
        var previousBox = sorted[0].boundingBox

        for block in sorted.dropFirst() {
            let box = block.boundingBox
            let sameVisualRow = abs(box.y - previousBox.y) <= max(0.008, min(box.height, previousBox.height) * 0.5)

            if sameVisualRow {
                if let last = currentLines.popLast() {
                    currentLines.append("\(last) \(block.text)")
                } else {
                    currentLines.append(block.text)
                }
                previousBox = box
                continue
            }

            // Gap between bottom of previous line and top of current line in Vision coordinates.
            let previousBottom = previousBox.y
            let currentTop = box.y + box.height
            let verticalGap = previousBottom - currentTop

            if verticalGap <= maxVerticalGap {
                currentLines.append(block.text)
            } else {
                let paragraph = joinLines(currentLines)
                if !paragraph.isEmpty {
                    paragraphs.append(paragraph)
                }
                currentLines = [block.text]
            }
            previousBox = box
        }

        let lastParagraph = joinLines(currentLines)
        if !lastParagraph.isEmpty {
            paragraphs.append(lastParagraph)
        }

        return paragraphs
    }

    private static func joinLines(_ lines: [String]) -> String {
        var result = ""
        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            if result.isEmpty {
                result = line
            } else if result.hasSuffix("-") && !result.hasSuffix("--") {
                // Rejoin hyphenated word broken across lines.
                result.removeLast()
                result += line
            } else {
                result += " " + line
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
