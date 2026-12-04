import CoreGraphics
import PerchCore

@MainActor func runGeometryChecks() {
    suite("hardware notch (14in MBP)") {
        let r = NotchGeometry.notchRect(screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982), safeAreaTop: 32,
                                        auxLeft: CGRect(x: 0, y: 950, width: 654, height: 32),
                                        auxRight: CGRect(x: 858, y: 950, width: 654, height: 32), menuBarHeight: 32)
        expectEqual(r.rect, CGRect(x: 654, y: 950, width: 204, height: 32))
        expect(r.isHardware, "hardware")
    }
    suite("hardware notch on a screen not at the origin") {
        // Built-in screen left of a primary external display; aux areas may be screen-local.
        let r = NotchGeometry.notchRect(screenFrame: CGRect(x: -1470, y: 0, width: 1470, height: 956), safeAreaTop: 32,
                                        auxLeft: CGRect(x: 0, y: 924, width: 645.5, height: 32),
                                        auxRight: CGRect(x: 824.5, y: 924, width: 645.5, height: 32), menuBarHeight: 32)
        expectEqual(r.rect, CGRect(x: -1470 + 645.5, y: 924, width: 179, height: 32))
        expect(r.isHardware, "hardware")
    }
    suite("external display virtual notch") {
        let r = NotchGeometry.notchRect(screenFrame: CGRect(x: 1512, y: 0, width: 2560, height: 1440), safeAreaTop: 0,
                                        auxLeft: nil, auxRight: nil, menuBarHeight: 25)
        expectEqual(r.rect, CGRect(x: 2697, y: 1415, width: 190, height: 25))
        expect(!r.isHardware, "virtual")
    }
    suite("missing aux area falls back") {
        let r = NotchGeometry.notchRect(screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982), safeAreaTop: 32,
                                        auxLeft: CGRect(x: 0, y: 950, width: 654, height: 32), auxRight: nil,
                                        menuBarHeight: 0)
        expect(!r.isHardware, "virtual")
        expectEqual(r.rect.height, 24, "default height when menu bar unknown")
    }
    suite("open frame") {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        expectEqual(NotchGeometry.openFrame(notch: CGRect(x: 654, y: 950, width: 204, height: 32),
                                            size: CGSize(width: 640, height: 380), screenFrame: screen),
                    CGRect(x: 436, y: 602, width: 640, height: 380))
        let small = CGRect(x: 0, y: 0, width: 700, height: 500)
        expectEqual(NotchGeometry.openFrame(notch: CGRect(x: 10, y: 468, width: 40, height: 32),
                                            size: CGSize(width: 640, height: 380), screenFrame: small),
                    CGRect(x: 0, y: 120, width: 640, height: 380))
        expectEqual(NotchGeometry.openFrame(notch: CGRect(x: 650, y: 468, width: 40, height: 32),
                                            size: CGSize(width: 640, height: 380), screenFrame: small).minX, 60)
    }
    suite("glow frame") {
        expectEqual(GlowGeometry.frame(notch: CGRect(x: 600, y: 1000, width: 200, height: 32), earWidth: 80),
                    CGRect(x: 380, y: 910, width: 640, height: 122))
    }
}
