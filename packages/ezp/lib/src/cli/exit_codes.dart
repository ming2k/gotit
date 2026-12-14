/// Process exit codes of the `ezp` CLI, following BSD `sysexits.h`.
abstract final class ExitCodes {
  /// Every input processed successfully.
  static const int ok = 0;

  /// A `--check` found a generated file out of date.
  static const int stale = 1;

  /// The command line was malformed.
  static const int usage = 64;

  /// At least one input is not a valid package.
  static const int dataError = 65;

  /// An input path does not exist.
  static const int noInput = 66;

  /// Reading or writing a file failed.
  static const int ioError = 74;
}
