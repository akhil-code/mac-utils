import ApplicationServices

@MainActor
protocol DockService {
    var isAvailable: Bool { get }
    var isAutoHideEnabled: Bool { get }
    func setAutoHide(_ enabled: Bool)
}

/// Uses the CoreDock functions in ApplicationServices. They apply instantly, without
/// restarting the Dock or asking for Automation permission.
///
/// They are not public API, so they are looked up at run time: if a future macOS removes
/// them, the switch is disabled instead of the app failing to launch.
struct SystemDockService: DockService {
    private typealias Getter = @convention(c) () -> DarwinBoolean
    private typealias Setter = @convention(c) (DarwinBoolean) -> Void

    private let getter: Getter?
    private let setter: Setter?

    init() {
        let path = "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"
        let handle = dlopen(path, RTLD_LAZY)
        getter = dlsym(handle, "CoreDockGetAutoHideEnabled").map { unsafeBitCast($0, to: Getter.self) }
        setter = dlsym(handle, "CoreDockSetAutoHideEnabled").map { unsafeBitCast($0, to: Setter.self) }
    }

    var isAvailable: Bool { getter != nil && setter != nil }
    var isAutoHideEnabled: Bool { getter?().boolValue ?? false }
    func setAutoHide(_ enabled: Bool) { setter?(DarwinBoolean(enabled)) }
}
