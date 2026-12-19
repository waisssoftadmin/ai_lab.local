import AppKit

// Official Run:ai mark from the product favicon: two green circles, the colon in Run:ai.
let size: CGFloat = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()

let canvas = NSRect(x: 0, y: 0, width: size, height: size)
NSColor.black.setFill()
NSBezierPath(roundedRect: canvas, xRadius: 220, yRadius: 220).fill()

// Favicon geometry is measured on a 256 px canvas and scaled to 1024.
let scale = size / 256
let green = NSColor(calibratedRed: 118.0 / 255.0, green: 185.0 / 255.0, blue: 0, alpha: 1)
green.setFill()
let diameter: CGFloat = 55 * scale
let centersFromTop: [CGFloat] = [78, 178]
for centerFromTop in centersFromTop {
    let cx = 128 * scale
    let cy = size - centerFromTop * scale
    NSBezierPath(ovalIn: NSRect(
        x: cx - diameter / 2,
        y: cy - diameter / 2,
        width: diameter,
        height: diameter
    )).fill()
}

image.unlockFocus()

guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else {
    fputs("icon render failed\n", stderr)
    exit(1)
}
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"
try png.write(to: URL(fileURLWithPath: out))
