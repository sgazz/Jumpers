import SpriteKit

final class LedgeNode: SKShapeNode {
    let size: CGSize

    init(center: CGPoint, size: CGSize = GameConstants.ledgeSize) {
        self.size = size
        super.init()
        position = center
        path = LedgeNode.makePath(size: size)
        fillColor = SKColor(red: 0.22, green: 0.23, blue: 0.25, alpha: 1)
        strokeColor = SKColor(red: 0.48, green: 0.50, blue: 0.55, alpha: 1)
        lineWidth = 2
        zPosition = 8
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var topY: CGFloat { position.y + size.height / 2 }
    var grabPoint: CGPoint { CGPoint(x: position.x, y: topY + GameConstants.climberRadius) }

    func canGrab(climberPosition: CGPoint, velocity: CGVector) -> Bool {
        let dx = abs(climberPosition.x - position.x)
        let dy = abs(climberPosition.y - grabPoint.y)
        let closeToTop = dx < size.width * 0.55 && dy < GameConstants.grabDistance
        return closeToTop && velocity.dy < 170
    }

    private static func makePath(size: CGSize) -> CGPath {
        let w = size.width / 2
        let h = size.height / 2
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -w, y: h - 3))
        path.addLine(to: CGPoint(x: -w * 0.45, y: h + 3))
        path.addLine(to: CGPoint(x: w * 0.2, y: h - 1))
        path.addLine(to: CGPoint(x: w, y: h + 2))
        path.addLine(to: CGPoint(x: w - 9, y: -h))
        path.addLine(to: CGPoint(x: -w + 7, y: -h - 2))
        path.closeSubpath()
        return path
    }
}
