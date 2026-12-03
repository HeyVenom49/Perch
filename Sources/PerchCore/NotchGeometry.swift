import CoreGraphics

public enum NotchGeometry {
    public static let virtualNotchWidth: CGFloat = 190

    /// The notch rectangle in screen coordinates (origin bottom-left, AppKit convention).
    /// Uses the hardware notch when the screen reports one; otherwise a virtual notch top-centre.
    public static func notchRect(screenFrame: CGRect, safeAreaTop: CGFloat, auxLeft: CGRect?, auxRight: CGRect?,
                                 menuBarHeight: CGFloat) -> (rect: CGRect, isHardware: Bool) {
        if safeAreaTop > 0, let l = auxLeft, let r = auxRight, r.minX > l.maxX {
            return (CGRect(x: l.maxX, y: screenFrame.maxY - safeAreaTop, width: r.minX - l.maxX, height: safeAreaTop), true)
        }
        let h = menuBarHeight > 0 ? menuBarHeight : 24
        return (CGRect(x: screenFrame.midX - virtualNotchWidth / 2, y: screenFrame.maxY - h,
                       width: virtualNotchWidth, height: h), false)
    }

    /// Frame of the open panel: centred under the notch, top flush with the screen, kept on-screen.
    public static func openFrame(notch: CGRect, size: CGSize, screenFrame: CGRect) -> CGRect {
        var x = notch.midX - size.width / 2
        x = min(max(x, screenFrame.minX), screenFrame.maxX - size.width)
        return CGRect(x: x, y: screenFrame.maxY - size.height, width: size.width, height: size.height)
    }
}
