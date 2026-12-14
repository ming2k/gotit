import 'dart:io';

import 'package:ezp/src/cli/ezp_cli.dart';

Future<void> main(List<String> args) async {
  exitCode = await EzpCli(out: stdout, err: stderr).run(args);
}
