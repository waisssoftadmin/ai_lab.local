import AppKit

// Unique ai_lab.local mark: a dark lab tile, a flask, and three connected nodes.
let size: CGFloat = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()

let canvas = NSRect(x: 0, y: 0, width: size, height: size)
NSColor(calibratedRed: 0.07, green: 0.10, blue: 0.16, alpha: 1).setFill()
NSBezierPath(roundedRect: canvas, xRadius: 220, yRadius: 220).fill()

let ring = NSBezierPath(roundedRect: canvas.insetBy(dx: 36, dy: 36), xRadius: 190, yRadius: 190)
NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 0.35).setStroke()
ring.lineWidth = 18
ring.stroke()

let flask = NSBezierPath()
flask.move(to: NSPoint(x: 430, y: 690))
flask.line(to: NSPoint(x: 594, y: 690))
flask.line(to: NSPoint(x: 594, y: 560))
flask.line(to: NSPoint(x: 700, y: 300))
flask.curve(to: NSPoint(x: 324, y: 300), controlPoint1: NSPoint(x: 760, y: 210), controlPoint2: NSPoint(x: 264, y: 210))
flask.line(to: NSPoint(x: 430, y: 560))
flask.close()
NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 1).setStroke()
flask.lineWidth = 28
flask.lineJoinStyle = .round
flask.stroke()

let liquid = NSBezierPath()
liquid.move(to: NSPoint(x: 368, y: 430))
liquid.line(to: NSPoint(x: 656, y: 430))
liquid.line(to: NSPoint(x: 700, y: 300))
liquid.curve(to: NSPoint(x: 324, y: 300), controlPoint1: NSPoint(x: 760, y: 210), controlPoint2: NSPoint(x: 264, y: 210))
liquid.close()
NSColor(calibratedRed: 0.18, green: 0.83, blue: 0.75, alpha: 1).setFill()
liquid.fill()

let nodes = [NSPoint(x: 250, y: 760), NSPoint(x: 512, y: 820), NSPoint(x: 774, y: 760)]
let links = NSBezierPath()
links.move(to: nodes[0])
links.line(to: nodes[1])
links.line(to: nodes[2])
NSColor(calibratedRed: 0.58, green: 0.77, blue: 0.99, alpha: 1).setStroke()
links.lineWidth = 16
links.stroke()
NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 1).setFill()
for node in nodes {
    NSBezierPath(ovalIn: NSRect(x: node.x - 34, y: node.y - 34, width: 68, height: 68)).fill()
}

image.unlockFocus()

guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else {
    fputs("icon render failed\n", stderr)
    exit(1)
}
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"
try png.write(to: URL(fileURLWithPath: out))
