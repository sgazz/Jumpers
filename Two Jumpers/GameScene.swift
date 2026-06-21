import CoreMotion
import SpriteKit
import UIKit

final class GameScene: SKScene {
    private let blue = ClimberNode(color: SKColor(red: 0.1, green: 0.55, blue: 1, alpha: 1))
    private let orange = ClimberNode(color: SKColor(red: 1, green: 0.5, blue: 0.1, alpha: 1))
    private let rope = RubberRopeSystem()
    private let motionManager = CMMotionManager()
    private lazy var spawner = LedgeSpawner(sceneWidth: size.width)
    private let gameCamera = SKCameraNode()
    private let scoreLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
    private let feedbackLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")

    private var anchorClimber: ClimberNode!
    private var freeClimber: ClimberNode!
    private var currentLedge: LedgeNode!
    private var nextLedge: LedgeNode!
    private var freeVelocity = CGVector(dx: 95, dy: -20)
    private var lastUpdate: TimeInterval = 0
    private var isDragging = false
    private var isLandingTransition = false
    private var isInFlight = false
    private var dragTarget: CGPoint?
    private var trailTimer: TimeInterval = 0
    private var tiltDebugTimer: TimeInterval = 0
    private var smoothedTiltX: CGFloat = 0
    private var tiltVelocityContribution: CGFloat = 0
    private var score = 0
    private var gameOver = false
    private var lifecycleObservers: [NSObjectProtocol] = []

    deinit {
        removeLifecycleObservers()
        stopTiltUpdates()
    }

    override func didMove(to view: SKView) {
        scaleMode = .resizeFill
        backgroundColor = SKColor(red: 0.035, green: 0.04, blue: 0.06, alpha: 1)
        camera = gameCamera
        addChild(gameCamera)
        addChild(rope.node)
        setupHUD()
        setupWorld()
        installLifecycleObservers()
        startTiltUpdates()
    }

    override func willMove(from view: SKView) {
        removeLifecycleObservers()
        stopTiltUpdates()
    }

    override func update(_ currentTime: TimeInterval) {
        guard !gameOver else { return }
        let dt = min(1 / 30, lastUpdate == 0 ? 1 / 60 : currentTime - lastUpdate)
        lastUpdate = currentTime

        anchorClimber.position = currentLedge.grabPoint
        if isDragging {
            let target = dragTarget ?? freeClimber.position
            let move = target - freeClimber.position
            freeClimber.position = freeClimber.position + move * GameConstants.dragFollowSmoothing
            freeVelocity = .zero
            tiltVelocityContribution = 0
            rope.updateDragVisual(anchor: anchorClimber.position, free: freeClimber.position)
            if rope.tension > 0.82 {
                pulseCamera()
            }
            followProgress()
            updateHUD()
            return
        }

        var force = GameConstants.gravity
        force += rope.springForce(anchor: anchorClimber.position, free: freeClimber.position, velocity: freeVelocity, deltaTime: dt)
        freeVelocity += force * CGFloat(dt)

        if canApplyTiltSteering {
            applyTiltSteering(deltaTime: dt, currentTime: currentTime)
        } else {
            tiltVelocityContribution *= GameConstants.tiltVelocityDecay
            if abs(tiltVelocityContribution) < 0.5 {
                tiltVelocityContribution = 0
            }
            freeClimber.setFlightLean(0)
        }

        freeVelocity = freeVelocity * GameConstants.damping
        let horizontalVelocity = freeVelocity.dx + tiltVelocityContribution
        freeClimber.position = freeClimber.position + CGVector(dx: horizontalVelocity, dy: freeVelocity.dy) * CGFloat(dt)

        if nextLedge.canGrab(climberPosition: freeClimber.position, velocity: freeVelocity) {
            grabNextLedge()
        }

        followProgress()
        updateHUD()
        checkFailure()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !gameOver, !isLandingTransition, let touch = touches.first else { return }
        isDragging = true
        tiltVelocityContribution = 0
        dragTarget = clampedDragPoint(touch.location(in: self))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isDragging, let touch = touches.first else { return }
        dragTarget = clampedDragPoint(touch.location(in: self))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        releaseJump()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        releaseJump()
    }

    private var canApplyTiltSteering: Bool {
        GameConstants.tiltSteeringEnabled && !isDragging && !isLandingTransition && !gameOver
    }

    private func startTiltUpdates() {
        guard GameConstants.tiltSteeringEnabled else { return }
        guard motionManager.isDeviceMotionAvailable else {
            print("Tilt: device motion unavailable")
            return
        }
        guard !motionManager.isDeviceMotionActive else { return }

        motionManager.deviceMotionUpdateInterval = 1.0 / 60.0
        motionManager.startDeviceMotionUpdates()
        print("Tilt: motion updates started")
    }

    private func stopTiltUpdates() {
        guard motionManager.isDeviceMotionActive else { return }
        motionManager.stopDeviceMotionUpdates()
        smoothedTiltX = 0
        print("Tilt: motion updates stopped")
    }

    private func applyTiltSteering(deltaTime: TimeInterval, currentTime: TimeInterval) {
        tiltVelocityContribution *= GameConstants.tiltVelocityDecay

        let rawTiltX = CGFloat(motionManager.deviceMotion?.gravity.x ?? 0)
        smoothedTiltX += (rawTiltX - smoothedTiltX) * GameConstants.tiltInputSmoothing

        tiltDebugTimer += deltaTime
        if tiltDebugTimer >= 0.5 {
            tiltDebugTimer = 0
            print("Tilt raw:", rawTiltX, "smooth:", smoothedTiltX, "contrib:", tiltVelocityContribution)
        }

        let deadZone = GameConstants.tiltDeadZone
        guard abs(smoothedTiltX) > deadZone else {
            freeClimber.setFlightLean(0)
            if abs(tiltVelocityContribution) < 0.5 {
                tiltVelocityContribution = 0
            }
            return
        }

        let direction: CGFloat = smoothedTiltX >= 0 ? 1 : -1
        let normalizedTilt = min(1, max(0, (abs(smoothedTiltX) - deadZone) / (1 - deadZone)))
        let curvedTilt = pow(normalizedTilt, GameConstants.tiltResponseCurve) * direction

        let desiredTiltVelocity = curvedTilt * GameConstants.tiltDesiredVelocityMultiplier
        let response = GameConstants.tiltVelocityResponsiveness * CGFloat(deltaTime)
        tiltVelocityContribution += (desiredTiltVelocity - tiltVelocityContribution) * min(1, response)
        tiltVelocityContribution = min(
            GameConstants.maxTiltVelocityContribution,
            max(-GameConstants.maxTiltVelocityContribution, tiltVelocityContribution)
        )

        freeVelocity.dx += curvedTilt * GameConstants.tiltAirControlNudge * CGFloat(deltaTime)

        freeClimber.setFlightLean(curvedTilt)
        spawnTiltTrail(tilt: curvedTilt, deltaTime: deltaTime)
    }

    private func setupWorld() {
        removeChildren(in: children.filter { $0 !== gameCamera && $0 !== rope.node })
        addChild(blue)
        addChild(orange)

        currentLedge = spawner.startingLedge(y: 140)
        nextLedge = spawner.nextLedge(above: currentLedge)
        addChild(currentLedge)
        addChild(nextLedge)

        anchorClimber = blue
        freeClimber = orange
        anchorClimber.position = currentLedge.grabPoint
        freeClimber.position = CGPoint(x: currentLedge.position.x + 82, y: currentLedge.position.y - 92)
        anchorClimber.setAnchored(true)
        freeClimber.setAnchored(false)
        freeVelocity = CGVector(dx: 110, dy: 0)
        isInFlight = false
        score = 0
        gameCamera.position = CGPoint(x: size.width / 2, y: size.height / 2)
    }

    private func setupHUD() {
        scoreLabel.fontSize = 22
        scoreLabel.horizontalAlignmentMode = .left
        scoreLabel.verticalAlignmentMode = .top
        scoreLabel.position = CGPoint(x: -size.width / 2 + 22, y: size.height / 2 - 34)
        scoreLabel.zPosition = 100
        gameCamera.addChild(scoreLabel)

        feedbackLabel.fontSize = 34
        feedbackLabel.alpha = 0
        feedbackLabel.position = CGPoint(x: 0, y: size.height / 2 - 120)
        feedbackLabel.zPosition = 100
        gameCamera.addChild(feedbackLabel)
    }

    private func releaseJump() {
        guard isDragging, !gameOver else { return }
        isDragging = false
        dragTarget = nil
        freeVelocity = rope.slingshotVelocity(anchor: anchorClimber.position, free: freeClimber.position, target: nextLedge.grabPoint)
        isInFlight = true
        showFeedback()
        rope.resetTension()
    }

    private func grabNextLedge() {
        burst(at: nextLedge.grabPoint)
        floatingText("GRAB!", at: nextLedge.grabPoint)
        freeClimber.position = nextLedge.grabPoint
        let oldAnchor: ClimberNode = anchorClimber
        let newAnchor: ClimberNode = freeClimber
        let yankDirection = (newAnchor.position - oldAnchor.position).normalized()
        anchorClimber.setAnchored(false)
        freeClimber.setAnchored(true)
        anchorClimber = newAnchor
        freeClimber = oldAnchor
        freeVelocity = yankDirection * GameConstants.landingYankPower + CGVector(dx: 0, dy: GameConstants.landingYankUpwardBoost)
        isInFlight = false
        smoothedTiltX = 0
        tiltVelocityContribution = 0
        isLandingTransition = true
        rope.pulse()
        freeClimber.removeAllActions()
        freeClimber.run(.sequence([
            .scaleX(to: 0.72, y: 1.34, duration: 0.07),
            .scale(to: 1, duration: 0.14)
        ]))
        currentLedge = nextLedge
        nextLedge = spawner.nextLedge(above: currentLedge)
        addChild(nextLedge)
        score += 1
        run(.sequence([
            .wait(forDuration: GameConstants.landingTransitionDuration),
            .run { [weak self] in
                self?.isLandingTransition = false
            }
        ]))
    }

    private func showFeedback() {
        let toTarget = (nextLedge.grabPoint - freeClimber.position).normalized()
        let targetSpeed = freeVelocity.dx * toTarget.dx + freeVelocity.dy * toTarget.dy
        let text: String
        if freeVelocity.dy > 80 && targetSpeed > 170 {
            text = "PERFECT"
            feedbackLabel.fontColor = .systemYellow
        } else if targetSpeed > 60 {
            text = "GOOD"
            feedbackLabel.fontColor = .systemGreen
        } else if freeVelocity.dy < -80 {
            text = "EARLY"
            feedbackLabel.fontColor = .systemBlue
        } else {
            text = "LATE"
            feedbackLabel.fontColor = .systemOrange
        }

        feedbackLabel.text = text
        feedbackLabel.removeAllActions()
        feedbackLabel.alpha = 1
        feedbackLabel.setScale(0.85)
        feedbackLabel.run(.sequence([.scale(to: 1.08, duration: 0.08), .fadeOut(withDuration: 0.55)]))
    }

    private func followProgress() {
        let targetY = max(size.height / 2, anchorClimber.position.y + 120)
        gameCamera.position.y += (targetY - gameCamera.position.y) * 0.06
        gameCamera.position.x = size.width / 2
    }

    private func updateHUD() {
        scoreLabel.text = "HEIGHT \(score)"
    }

    private func checkFailure() {
        let bottom = gameCamera.position.y - size.height / 2 - GameConstants.forgivingFallDistance
        if rope.didOverstretchTooLong || (blue.position.y < bottom && orange.position.y < bottom) {
            gameOver = true
            feedbackLabel.text = "TRY AGAIN"
            feedbackLabel.fontColor = .white
            feedbackLabel.alpha = 1
            run(.sequence([.wait(forDuration: 1.1), .run { [weak self] in self?.restart() }]))
        }
    }

    private func restart() {
        gameOver = false
        isDragging = false
        isLandingTransition = false
        isInFlight = false
        dragTarget = nil
        smoothedTiltX = 0
        tiltVelocityContribution = 0
        rope.resetTension()
        spawner = LedgeSpawner(sceneWidth: size.width)
        setupWorld()
    }

    private func clampedDragPoint(_ point: CGPoint) -> CGPoint {
        let offset = point - anchorClimber.position
        let distance = offset.length
        guard distance > GameConstants.maxDragDistance else { return point }
        return anchorClimber.position + offset.normalized() * GameConstants.maxDragDistance
    }

    private func installLifecycleObservers() {
        let center = NotificationCenter.default
        lifecycleObservers = [
            center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                self?.stopTiltUpdates()
            },
            center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                self?.startTiltUpdates()
            }
        ]
    }

    private func removeLifecycleObservers() {
        lifecycleObservers.forEach { NotificationCenter.default.removeObserver($0) }
        lifecycleObservers.removeAll()
    }

    private func spawnTiltTrail(tilt: CGFloat, deltaTime: TimeInterval) {
        guard abs(tilt) > 0.06 else { return }
        trailTimer += deltaTime
        guard trailTimer > 0.06 else { return }
        trailTimer = 0

        let dot = SKShapeNode(circleOfRadius: 2.5)
        dot.fillColor = freeClimber.fillColor.withAlphaComponent(0.3)
        dot.strokeColor = .clear
        dot.position = freeClimber.position + CGVector(dx: -tilt * 10, dy: -4)
        dot.zPosition = 15
        addChild(dot)
        dot.run(.sequence([.fadeOut(withDuration: 0.2), .removeFromParent()]))
    }

    private func pulseCamera() {
        guard rope.tension > 0.78 else { return }
        gameCamera.position.x = size.width / 2 + CGFloat.random(in: -1.3...1.3)
    }

    private func burst(at point: CGPoint) {
        for _ in 0..<10 {
            let dot = SKShapeNode(circleOfRadius: CGFloat.random(in: 2...4))
            dot.fillColor = .white
            dot.strokeColor = .clear
            dot.position = point
            dot.zPosition = 30
            addChild(dot)
            let move = CGVector(dx: CGFloat.random(in: -42...42), dy: CGFloat.random(in: 8...62))
            dot.run(.sequence([.group([.moveBy(x: move.dx, y: move.dy, duration: 0.38), .fadeOut(withDuration: 0.38)]), .removeFromParent()]))
        }
    }

    private func floatingText(_ text: String, at point: CGPoint) {
        let label = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        label.text = text
        label.fontSize = 20
        label.fontColor = .systemYellow
        label.position = point + CGVector(dx: 0, dy: 28)
        label.zPosition = 60
        addChild(label)
        label.run(.sequence([
            .group([.moveBy(x: 0, y: 42, duration: 0.48), .fadeOut(withDuration: 0.48)]),
            .removeFromParent()
        ]))
    }
}
