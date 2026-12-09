import AppKit

enum StatusIconRenderer {
    static func statusImage(_ meters: [(icon: NSImage, label: String)]) -> NSImage {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 14, weight: .medium),
            .foregroundColor: NSColor.black,
        ]
        let labels = meters.map { NSAttributedString(string: $0.label, attributes: attributes) }
        let labelSizes = labels.map { $0.size() }
        let iconGap: CGFloat = 2
        let meterGap: CGFloat = 7
        let width = zip(meters, labelSizes).reduce(CGFloat.zero) { total, meter in
            total + meter.0.icon.size.width + iconGap + ceil(meter.1.width)
        } + meterGap * CGFloat(max(0, meters.count - 1))

        let image = NSImage(size: NSSize(width: max(width, 18), height: 20), flipped: false) { bounds in
            var x = bounds.minX
            for (index, meter) in meters.enumerated() {
                let size = meter.icon.size
                meter.icon.draw(
                    at: NSPoint(x: x, y: bounds.midY - size.height / 2),
                    from: .zero,
                    operation: .sourceOver,
                    fraction: 1
                )
                x += size.width + iconGap
                let labelSize = labelSizes[index]
                labels[index].draw(at: NSPoint(x: x, y: floor(bounds.midY - labelSize.height / 2)))
                x += ceil(labelSize.width) + meterGap
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    static func statusIcon(logo: NSImage?, fiveHoursRemaining: Double?) -> NSImage {
        NSImage(size: NSSize(width: 18, height: 18), flipped: false) { bounds in
            let center = NSPoint(x: bounds.midX, y: bounds.midY)
            if let remaining = fiveHoursRemaining {
                let radius = 7.75
                let track = NSBezierPath(ovalIn: NSRect(
                    x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2
                ))
                track.lineWidth = 1.4
                NSColor.black.withAlphaComponent(0.25).setStroke()
                track.stroke()

                NSColor.black.setStroke()
                if remaining >= 100 {
                    track.stroke()
                } else if remaining > 0 {
                    let progress = NSBezierPath()
                    progress.appendArc(
                        withCenter: center,
                        radius: radius,
                        startAngle: 90,
                        endAngle: 90 - remaining * 3.6,
                        clockwise: true
                    )
                    progress.lineWidth = track.lineWidth
                    progress.lineCapStyle = .round
                    progress.stroke()
                }
            }

            let mark = logo ?? NSImage(systemSymbolName: "circle.hexagongrid.fill", accessibilityDescription: nil)
            let logoSize: CGFloat = fiveHoursRemaining == nil ? 13 : 11
            let logoBounds = NSRect(
                x: center.x - logoSize / 2,
                y: center.y - logoSize / 2,
                width: logoSize,
                height: logoSize
            )
            mark?.draw(in: logoBounds, from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
    }
}
