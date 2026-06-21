import SpriteKit

final class RubberRopeSystem {
    let node = SKShapeNode()
    private(set) var tension: CGFloat = 0
    private var overstretchTime: TimeInterval = 0

    init() {
        node.strokeColor = .cyan
        node.lineCap = .round
        node.lineWidth = 5
        node.glowWidth = 6
        node.zPosition = 12
    }

    func charge(deltaTime: TimeInterval) {
        tension = min(GameConstants.maxTension, tension + CGFloat(deltaTime) * GameConstants.tensionChargeRate)
    }

    func resetTension() {
        tension = 0
    }

    func updateDragVisual(anchor: CGPoint, free: CGPoint) {
        let distance = (free - anchor).length
        tension = min(GameConstants.maxTension, distance / GameConstants.maxDragDistance)
        overstretchTime = 0
        updateVisual(anchor: anchor, free: free, distance: distance)
    }

    func pulse() {
        node.removeAction(forKey: "ropePulse")
        let pulse = SKAction.sequence([
            .group([.customAction(withDuration: GameConstants.ropePulseDuration) { node, elapsed in
                let progress = elapsed / GameConstants.ropePulseDuration
                let glow = 38 - progress * 16
                let width = 18 - progress * 7
                (node as? SKShapeNode)?.glowWidth = glow
                (node as? SKShapeNode)?.lineWidth = width
            }]),
            .wait(forDuration: 0.02)
        ])
        node.run(pulse, withKey: "ropePulse")
    }

    func springForce(anchor: CGPoint, free: CGPoint, velocity: CGVector, deltaTime: TimeInterval) -> CGVector {
        let offset = anchor - free
        let distance = offset.length
        updateVisual(anchor: anchor, free: free, distance: distance)

        guard distance > GameConstants.restLength + GameConstants.ropeSlackBeforePull else {
            overstretchTime = 0
            return .zero
        }

        if distance > GameConstants.maxStretchLength {
            overstretchTime += deltaTime
        } else {
            overstretchTime = max(0, overstretchTime - deltaTime)
        }

        let dir = offset.normalized()
        let stretch = min(
            distance - GameConstants.restLength - GameConstants.ropeSlackBeforePull,
            GameConstants.maxStretchLength - GameConstants.restLength
        )
        let stretchRatio = max(0, min(1, stretch / (GameConstants.maxStretchLength - GameConstants.restLength)))
        let delayedPull = stretchRatio * stretchRatio
        let radialVelocity = velocity.dx * dir.dx + velocity.dy * dir.dy
        let force = stretch * GameConstants.ropeSpringStrength * (0.2 + delayedPull + tension * 0.85) - radialVelocity * GameConstants.ropeDamping
        return dir * max(0, force)
    }

    func slingshotVelocity(anchor: CGPoint, free: CGPoint, target: CGPoint) -> CGVector {
        let towardTarget = (target - free).normalized()
        let stretchVector = free - anchor
        let stretchDistance = stretchVector.length
        let launchDirection = CGVector(dx: -stretchVector.dx, dy: -stretchVector.dy).normalized()
        let assist = GameConstants.targetAssistStrength
        let finalDirection = CGVector(
            dx: launchDirection.dx * (1 - assist) + towardTarget.dx * assist,
            dy: launchDirection.dy * (1 - assist) + towardTarget.dy * assist
        ).normalized()
        let normalizedStretch = min(1, stretchDistance / GameConstants.maxDragDistance)
        let rawPower = stretchDistance * GameConstants.slingshotPower
        let impulseStrength = min(GameConstants.maxLaunchPower, max(GameConstants.minLaunchPower, rawPower))
        return finalDirection * impulseStrength + CGVector(dx: 0, dy: normalizedStretch * 150)
    }

    var didOverstretchTooLong: Bool {
        overstretchTime > GameConstants.overstretchGrace
    }

    private func updateVisual(anchor: CGPoint, free: CGPoint, distance: CGFloat) {
        let path = CGMutablePath()
        let visualDistance = distance * GameConstants.ropeStretchVisualMultiplier
        let stretchRatio = max(0, min(1, (visualDistance - GameConstants.restLength) / (GameConstants.maxStretchLength - GameConstants.restLength)))
        let sag = 18 + stretchRatio * 42 - tension * 18
        let mid = CGPoint(x: (anchor.x + free.x) / 2, y: (anchor.y + free.y) / 2 - sag)
        path.move(to: anchor)
        path.addQuadCurve(to: free, control: mid)
        node.path = path
        node.lineWidth = 4 + tension * 14 + stretchRatio * 7
        node.glowWidth = 6 + tension * 24 + stretchRatio * 14
        node.strokeColor = SKColor(
            red: 0.3 + tension * 0.85,
            green: 0.95,
            blue: 1,
            alpha: min(1, 0.55 + distance / GameConstants.maxStretchLength * 0.45)
        )
    }
}
