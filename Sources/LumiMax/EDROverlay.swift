import AppKit
import MetalKit

/// A 1x1 pixel Metal window hidden in the display's rounded corner.
/// Its EDR layer asks macOS to switch the panel into HDR mode, which unlocks
/// brightness above the normal SDR limit for the whole screen.
final class EDROverlay: NSObject, MTKViewDelegate {
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private var window: NSWindow?
    private var metalView: MTKView?
    private var keepAlive: Timer?
    private var edrRequested = false
    private var mountedDisplayID: CGDirectDisplayID?

    /// Almost transparent value, enough for the compositor to keep the frame.
    private let overlayClearColor = MTLClearColor(red: 0.016, green: 0.016, blue: 0.016, alpha: 0.01)

    /// Returns nil when Metal is not available on this Mac.
    static func create() -> EDROverlay? {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else { return nil }
        return EDROverlay(device: device, queue: queue)
    }

    private init(device: MTLDevice, queue: MTLCommandQueue) {
        self.device = device
        self.queue = queue
        super.init()
    }

    // MARK: Window

    /// Places the overlay in the bottom-left corner of the given screen.
    /// The window is created only once and reused to avoid releasing an EDR layer.
    func mount(on screen: NSScreen) {
        let screenID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        let frame = NSRect(x: screen.frame.minX, y: screen.frame.minY, width: 1, height: 1)
        if let window {
            if window.frame != frame {
                window.setFrame(frame, display: true)
            }
            mountedDisplayID = screenID
            return
        }

        let w = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.canHide = false
        w.isReleasedWhenClosed = false
        w.hidesOnDeactivate = false
        w.isMovable = false
        w.animationBehavior = .none
        w.level = .screenSaver
        w.collectionBehavior = [.stationary, .canJoinAllSpaces, .ignoresCycle, .fullScreenAuxiliary]

        let view = MTKView(frame: NSRect(x: 0, y: 0, width: 1, height: 1), device: device)
        view.colorPixelFormat = .rgba16Float
        view.framebufferOnly = true
        view.clearColor = overlayClearColor
        view.isPaused = true
        view.enableSetNeedsDisplay = false
        view.autoResizeDrawable = false
        view.drawableSize = CGSize(width: 1, height: 1)
        view.delegate = self
        if let layer = view.layer as? CAMetalLayer {
            layer.isOpaque = false
            layer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)
            layer.wantsExtendedDynamicRangeContent = false
        }

        w.contentView = view
        w.orderFrontRegardless()
        window = w
        metalView = view
        mountedDisplayID = screenID
    }

    var displayID: CGDirectDisplayID? { mountedDisplayID }

    // MARK: EDR

    func enableEDR() {
        guard let view = metalView, let layer = view.layer as? CAMetalLayer else { return }
        edrRequested = true
        layer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)
        layer.wantsExtendedDynamicRangeContent = true
        view.clearColor = overlayClearColor
        renderFrame()
        startKeepAlive()
        window?.orderFrontRegardless()
    }

    func disableEDR() {
        edrRequested = false
        keepAlive?.invalidate()
        keepAlive = nil
        if let layer = metalView?.layer as? CAMetalLayer {
            layer.wantsExtendedDynamicRangeContent = false
        }
    }

    /// Re-requests EDR, for example when the system silently dropped it.
    func refreshEDR() {
        guard edrRequested, let layer = metalView?.layer as? CAMetalLayer else { return }
        layer.wantsExtendedDynamicRangeContent = false
        layer.wantsExtendedDynamicRangeContent = true
        renderFrame()
    }

    func renderFrame() {
        guard edrRequested, let view = metalView else { return }
        view.draw()
    }

    private func startKeepAlive() {
        keepAlive?.invalidate()
        let timer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.renderFrame()
        }
        RunLoop.main.add(timer, forMode: .common)
        keepAlive = timer
    }

    // MARK: MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard edrRequested,
              let drawable = view.currentDrawable,
              let descriptor = view.currentRenderPassDescriptor,
              let buffer = queue.makeCommandBuffer() else { return }
        if let encoder = buffer.makeRenderCommandEncoder(descriptor: descriptor) {
            encoder.endEncoding()
        }
        buffer.present(drawable)
        buffer.commit()
    }
}
