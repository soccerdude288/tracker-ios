// icon-gen.swift — renders the 1024×1024 App Store icon from the BrandMark
// motif (teal field, white trend line, coral dot). Full-bleed, opaque, no
// rounded corners (iOS applies the mask). Run: `swift tools/icon-gen.swift`.
// Output: Tracker/Tracker/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png
//
// Geometry mirrors BrandMarkView (AuthFlowView.swift) on a 100-unit canvas.

import SwiftUI
import ImageIO
import UniformTypeIdentifiers
import Dispatch

let teal  = Color(red: 0x00/255.0, green: 0x9B/255.0, blue: 0x97/255.0)
let coral = Color(red: 0xCD/255.0, green: 0x6F/255.0, blue: 0x49/255.0)
let side: CGFloat = 1024

struct IconView: View {
    var body: some View {
        ZStack {
            teal
            Canvas { context, size in
                // Map the 100-unit motif into a centered ~58% region.
                let region = size.width * 0.58
                let s = region / 100
                let originX = (size.width - region) / 2
                let originY = (size.height - region) / 2
                func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                    CGPoint(x: originX + x * s, y: originY + y * s)
                }
                var line = Path()
                line.move(to: P(20, 64))
                line.addLine(to: P(42, 44))
                line.addLine(to: P(56, 56))
                line.addLine(to: P(82, 26))
                context.stroke(line, with: .color(.white),
                               style: StrokeStyle(lineWidth: 9 * s,
                                                  lineCap: .round, lineJoin: .round))
                let r = 8.5 * s
                let c = P(82, 26)
                let dot = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
                context.fill(Path(ellipseIn: dot), with: .color(coral))
                context.stroke(Path(ellipseIn: dot), with: .color(.white), lineWidth: 3 * s)
            }
        }
        .frame(width: side, height: side)
    }
}

@MainActor
func render() {
    let renderer = ImageRenderer(content: IconView())
    renderer.scale = 1
    renderer.isOpaque = true
    guard let cg = renderer.cgImage else { fputs("render failed\n", stderr); exit(1) }
    let out = "Tracker/Tracker/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
    let url = URL(fileURLWithPath: out)
    guard let dest = CGImageDestinationCreateWithURL(
        url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fputs("dest failed\n", stderr); exit(1)
    }
    CGImageDestinationAddImage(dest, cg, nil)
    guard CGImageDestinationFinalize(dest) else { fputs("write failed\n", stderr); exit(1) }
    print("wrote \(out) (\(cg.width)×\(cg.height))")
}

DispatchQueue.main.async {
    MainActor.assumeIsolated { render() }
    exit(0)
}
dispatchMain()
