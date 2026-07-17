import AppKit

public enum IconTinterError: Error, Equatable {
    case invalidColor(String)
    case baseIconLoadFailed
    case iconutilFailed(Int32)
}

extension NSColor {
    public convenience init(hexString: String) throws {
        var s = hexString
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let value = Int(s, radix: 16) else {
            throw IconTinterError.invalidColor(hexString)
        }
        let r = CGFloat((value >> 16) & 0xFF) / 255.0
        let g = CGFloat((value >> 8) & 0xFF) / 255.0
        let b = CGFloat(value & 0xFF) / 255.0
        self.init(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }
}
