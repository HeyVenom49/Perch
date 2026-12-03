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
}
