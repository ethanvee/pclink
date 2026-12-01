import 'dart:io';

/// What the "Host server" settings tab shows about the local server.
class ServerHostStatus {
  /// hbbs, the ID server, answers on its TCP port.
  final bool idUp;

  /// hbbr, the relay server, answers on its TCP port.
  final bool relayUp;

  /// PcLink started the running programs (it has their process IDs).
  final bool ours;

  /// The server's public key; empty until hbbs has created its key pair.
  final String key;

  const ServerHostStatus(
      {required this.idUp,
      required this.relayUp,
      required this.ours,
      required this.key});

  bool get running => idUp && relayUp;
  bool get stopped => !idUp && !relayUp;
}

/// Runs the RustDesk server programs bundled with PcLink (hbbs and hbbr) on
/// this computer, so this and other devices can use it as their server.
///
/// The programs run detached: they keep running after PcLink closes, until
/// they are stopped here or the computer restarts. Their keys, database and
/// logs live in [dataDir].
class ServerHost {
  // hbbs also listens on TCP 21115 (NAT test) and 21118 (web), hbbr on 21119.
  static const int idPort = 21116;
  static const int relayPort = 21117;
  static const List<String> _programs = ['hbbs', 'hbbr'];

  static bool get supported => Platform.isWindows || Platform.isLinux;

  static String get _sep => Platform.pathSeparator;
  static String get _exe => Platform.isWindows ? '.exe' : '';

  /// The folder with the bundled hbbs and hbbr, or null when this build has none.
  static String? bundledDir() {
    final dir =
        '${File(Platform.resolvedExecutable).parent.path}${_sep}server';
    for (final name in _programs) {
      if (!File('$dir$_sep$name$_exe').existsSync()) {
        return null;
      }
    }
    return dir;
  }

  /// The folder for the server's keys, database, logs and process IDs.
  static String dataDir(String appName) {
    final env = Platform.environment;
    if (Platform.isWindows) {
      final base = env['APPDATA'] ?? Directory.systemTemp.path;
      return '$base$_sep$appName${_sep}server';
    }
    final xdg = env['XDG_CONFIG_HOME'] ?? '';
    final base = xdg.isNotEmpty
        ? xdg
        : '${env['HOME'] ?? Directory.systemTemp.path}/.config';
    return '$base/${appName.toLowerCase()}/server';
  }

  static Future<ServerHostStatus> status(String appName) async {
    final dir = dataDir(appName);
    final idUp = await _listening(idPort);
    final relayUp = await _listening(relayPort);
    var ours = false;
    for (final name in _programs) {
      final pid = _readPid(dir, name);
      if (pid != null && await _isOurs(pid, name)) {
        ours = true;
      }
    }
    var key = '';
    try {
      key = File('$dir${_sep}id_ed25519.pub').readAsStringSync().trim();
    } catch (_) {}
    return ServerHostStatus(
        idUp: idUp, relayUp: relayUp, ours: ours, key: key);
  }

  /// Starts hbbs and hbbr. Returns null on success, otherwise an English
  /// message for the user. [relayHost], when set, is the public address hbbs
  /// gives devices for relayed connections; otherwise each device relays
  /// through the address it reaches this server by.
  static Future<String?> start(String appName, {String relayHost = ''}) async {
    final bundled = bundledDir();
    if (bundled == null) {
      return 'This build of PcLink does not include the server programs.';
    }
    final dir = Directory(dataDir(appName));
    try {
      await dir.create(recursive: true);
    } catch (e) {
      return 'Cannot create the server folder: $e';
    }
    final binDir = await _runnableDir(bundled, dir.path);
    for (final name in _programs) {
      final port = name == 'hbbs' ? idPort : relayPort;
      if (await _listening(port)) {
        final running = _readPid(dir.path, name);
        if (running != null && await _isOurs(running, name)) {
          continue;
        }
        return 'Another program is already using port $port.';
      }
      final int pid;
      try {
        pid = await _launch('$binDir$_sep$name$_exe', dir.path, name,
            relayHost: relayHost);
      } catch (e) {
        return 'Cannot start $name: $e';
      }
      File('${dir.path}$_sep$name.pid').writeAsStringSync('$pid');
      if (name == 'hbbs') {
        // hbbr signs with the key pair hbbs creates on its first start.
        await _waitFor(
            () async =>
                File('${dir.path}${_sep}id_ed25519.pub').existsSync(),
            const Duration(seconds: 5));
      }
    }
    final up = await _waitFor(
        () async => await _listening(idPort) && await _listening(relayPort),
        const Duration(seconds: 10));
    if (!up) {
      return 'The server did not start. Make sure ports 21115-21119 are free, then try again.';
    }
    return null;
  }

  /// Stops the hbbs and hbbr that PcLink started.
  static Future<void> stop(String appName) async {
    final dir = dataDir(appName);
    for (final name in _programs.reversed) {
      final pid = _readPid(dir, name);
      if (pid != null && await _isOurs(pid, name)) {
        Process.killPid(pid);
      }
    }
    await _waitFor(
        () async => !await _listening(idPort) && !await _listening(relayPort),
        const Duration(seconds: 5));
    for (final name in _programs) {
      final pid = _readPid(dir, name);
      // Escalate on Linux if a program ignored SIGTERM.
      if (pid != null && Platform.isLinux && await _isOurs(pid, name)) {
        Process.killPid(pid, ProcessSignal.sigkill);
      }
      try {
        File('$dir$_sep$name.pid').deleteSync();
      } catch (_) {}
    }
  }

  /// This computer's IPv4 addresses, likely LAN addresses first.
  static Future<List<String>> addresses() async {
    const virtualAdapters = [
      'vethernet',
      'wsl',
      'virtualbox',
      'vmware',
      'docker',
      'veth',
      'virbr',
      'br-',
    ];
    final scored = <String, int>{};
    try {
      final interfaces = await NetworkInterface.list(
          includeLoopback: false, type: InternetAddressType.IPv4);
      for (final i in interfaces) {
        final name = i.name.toLowerCase();
        final isVirtual = virtualAdapters.any((v) => name.contains(v));
        for (final a in i.addresses) {
          if (a.isLinkLocal || scored.containsKey(a.address)) {
            continue;
          }
          scored[a.address] =
              (_isPrivate(a.address) ? 2 : 0) + (isVirtual ? 0 : 1);
        }
      }
    } catch (_) {}
    final list = scored.keys.toList();
    list.sort((a, b) => scored[b]!.compareTo(scored[a]!));
    return list;
  }

  static bool _isPrivate(String ip) =>
      ip.startsWith('10.') ||
      ip.startsWith('192.168.') ||
      RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(ip);

  static Future<int> _launch(String exe, String workDir, String name,
      {String relayHost = ''}) async {
    // hbbs requires the server key by default; "-k _" makes hbbr require it too,
    // so only devices given this server's key can use the relay.
    final args = name == 'hbbr'
        ? const ['-k', '_']
        : (relayHost.isNotEmpty ? ['-r', relayHost] : const <String>[]);
    if (Platform.isWindows) {
      // Detached: no console window, and it outlives PcLink.
      final p = await Process.start(exe, args,
          workingDirectory: workDir, mode: ProcessStartMode.detached);
      return p.pid;
    }
    // exec keeps the PID, and the log lands next to the keys.
    final p = await Process.start(
        '/bin/sh',
        [
          '-c',
          'log="\$1"; shift; exec "\$@" >>"\$log" 2>&1',
          'sh',
          '$workDir/$name.log',
          exe,
          ...args,
        ],
        workingDirectory: workDir,
        mode: ProcessStartMode.detached);
    return p.pid;
  }

  // An AppImage's files disappear when it exits, so run copies from the data folder.
  static Future<String> _runnableDir(String bundled, String data) async {
    if (!Platform.isLinux || !Platform.environment.containsKey('APPIMAGE')) {
      return bundled;
    }
    final dest = '$data/bin';
    try {
      await Directory(dest).create(recursive: true);
      for (final name in _programs) {
        final src = File('$bundled/$name');
        final dst = File('$dest/$name');
        if (!dst.existsSync() || dst.lengthSync() != src.lengthSync()) {
          await src.copy(dst.path);
          await Process.run('chmod', ['755', dst.path]);
        }
      }
      return dest;
    } catch (_) {
      return bundled;
    }
  }

  static Future<bool> _isOurs(int pid, String name) async {
    if (Platform.isLinux) {
      try {
        return File('/proc/$pid/comm').readAsStringSync().trim() == name;
      } catch (_) {
        return false;
      }
    }
    // Reading another process's name on Windows needs a helper process, so
    // trust the recorded PID while its port still answers.
    return _listening(name == 'hbbs' ? idPort : relayPort);
  }

  static int? _readPid(String dir, String name) {
    try {
      return int.tryParse(File('$dir$_sep$name.pid').readAsStringSync().trim());
    } catch (_) {
      return null;
    }
  }

  static Future<bool> _listening(int port) async {
    try {
      final socket = await Socket.connect(InternetAddress.loopbackIPv4, port,
          timeout: const Duration(milliseconds: 500));
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _waitFor(
      Future<bool> Function() test, Duration limit) async {
    final end = DateTime.now().add(limit);
    while (DateTime.now().isBefore(end)) {
      if (await test()) {
        return true;
      }
      await Future.delayed(const Duration(milliseconds: 250));
    }
    return test();
  }
}
