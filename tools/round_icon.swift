// Scales an image to a main-menu icon size with its corners rounded off as
// transparency, as every cached main-menu icon has (radius about 5.3% of the
// width: 10 px at 188, 15 px at 284).  The menu draws unfocused icons as they
// are, so a full rectangle shows square corners.
// Usage: swift round_icon.swift <image> <width> <height> <out.png>...
import AppKit

let args = CommandLine.arguments
guard let src = NSImage(contentsOfFile: args[1]) else { fatalError("cannot read \(args[1])") }
let W = Double(args[2])!, H = Double(args[3])!

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSGraphicsContext.current?.imageInterpolation = .high
let radius = (W * 0.053).rounded()
let tile = NSRect(x: 0, y: 0, width: W, height: H)
NSBezierPath(roundedRect: tile, xRadius: radius, yRadius: radius).addClip()
src.draw(in: tile, from: .zero, operation: .sourceOver, fraction: 1)
NSGraphicsContext.restoreGraphicsState()

let png = rep.representation(using: .png, properties: [:])!
for out in args[4...] { try! png.write(to: URL(fileURLWithPath: out)) }
