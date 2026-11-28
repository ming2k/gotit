/// Declares what the current platform can actually do.
///
/// Features read capabilities, never the operating system: a desktop build on a
/// touchscreen laptop still has no haptic motor, and a tablet still has a share
/// sheet. Capability flags are the single source of truth for hiding or
/// disabling platform-specific UI.
class AppCapabilities {
  /// Device vibration motor is available for answer feedback.
  final bool haptics;

  /// OS share sheet / share intent is available.
  final bool shareSheet;

  /// A native "save as" dialog is the correct export affordance.
  final bool saveFileDialog;

  /// Window chrome, resizing, and keyboard input are first-class.
  final bool desktopWindow;

  /// Startup must probe secure storage because the OS may have a locked,
  /// missing, or sandboxed keyring rather than a hardware-backed keystore.
  final bool probeSecureStorage;

  /// `SystemChrome` edge-to-edge and system UI modes apply.
  final bool systemChrome;

  const AppCapabilities({
    required this.haptics,
    required this.shareSheet,
    required this.saveFileDialog,
    required this.desktopWindow,
    required this.probeSecureStorage,
    required this.systemChrome,
  });

  /// Android / iOS.
  static const AppCapabilities mobile = AppCapabilities(
    haptics: true,
    shareSheet: true,
    saveFileDialog: false,
    desktopWindow: false,
    probeSecureStorage: false,
    systemChrome: true,
  );

  /// Linux / Windows / macOS desktop.
  static const AppCapabilities desktop = AppCapabilities(
    haptics: false,
    shareSheet: false,
    saveFileDialog: true,
    desktopWindow: true,
    probeSecureStorage: true,
    systemChrome: false,
  );
}
