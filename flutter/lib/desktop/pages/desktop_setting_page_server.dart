part of 'desktop_setting_page.dart';

/// Settings tab that runs the bundled RustDesk server (hbbs and hbbr) on this
/// computer and shows how this and other devices connect to it.
class _ServerHost extends StatefulWidget {
  const _ServerHost({Key? key}) : super(key: key);

  @override
  State<_ServerHost> createState() => _ServerHostState();
}

class _ServerHostState extends State<_ServerHost>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  static const _kPublicAddressOption = 'pclink-server-public-address';

  final scrollController = ScrollController();
  late final TextEditingController _publicController = TextEditingController(
      text: bind.mainGetLocalOption(key: _kPublicAddressOption));
  final String _appName = bind.mainGetAppNameSync();
  final bool _bundled = ServerHost.bundledDir() != null;
  bool locked = !isWeb && bind.mainIsInstalled();
  ServerHostStatus? _status;
  List<String> _addresses = [];
  String _address = '';
  String _busy = '';
  String _error = '';
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    scrollController.dispose();
    _publicController.dispose();
    super.dispose();
  }

  /// The address other devices are told to use: the public one when set.
  String get _shareAddress {
    final public = _publicController.text.trim();
    return public.isNotEmpty ? public : _address;
  }

  Future<void> _refresh() async {
    final status = await ServerHost.status(_appName);
    final addresses = await ServerHost.addresses();
    if (!mounted) return;
    setState(() {
      _status = status;
      _addresses = addresses;
      if (!addresses.contains(_address)) {
        _address = addresses.isNotEmpty ? addresses.first : '';
      }
    });
  }

  Future<void> _run(String busy, Future<String?> Function() action) async {
    setState(() {
      _busy = busy;
      _error = '';
    });
    final error = await action();
    await _refresh();
    if (!mounted) return;
    setState(() {
      _busy = '';
      _error = error ?? '';
    });
  }

  bool _usedHere() {
    final server =
        bind.mainGetOptionSync(key: 'custom-rendezvous-server').trim();
    if (server.isEmpty) return false;
    final host = server.split(':').first;
    return host == '127.0.0.1' ||
        host == 'localhost' ||
        host == _shareAddress ||
        _addresses.contains(host);
  }

  Future<void> _useServer(ServerConfig config, String message) async {
    await setServerConfig(null, null, config);
    if (!mounted) return;
    setState(() {});
    showToast(translate(message));
  }

  void _openFolder() {
    final dir = ServerHost.dataDir(_appName);
    try {
      Directory(dir).createSync(recursive: true);
      launchUrl(Uri.file(dir));
    } catch (e) {
      showToast('$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final status = _status;
    final key = status?.key ?? '';
    final ready = status != null && status.running && status.ours;
    return ListView(controller: scrollController, children: [
      _lock(locked, 'Unlock Network Settings', () {
        locked = false;
        setState(() {});
      }),
      preventMouseKeyBuilder(
        block: locked,
        child: Column(children: [
          _hostCard(context, status),
          if (ready && key.isNotEmpty) _devicesCard(context, key),
          _internetCard(context),
        ]),
      ),
    ]).marginOnly(bottom: _kListViewBottomMargin);
  }

  Widget _text(String text, {Color? color, double? size}) {
    return Text(translate(text),
            style: TextStyle(color: color, fontSize: size ?? _kContentFontSize))
        .marginOnly(left: _kContentHMargin);
  }

  Widget _hostCard(BuildContext context, ServerHostStatus? s) {
    String state;
    Color color;
    if (_busy.isNotEmpty) {
      state = _busy;
      color = Colors.orange;
    } else if (s == null) {
      state = 'Checking...';
      color = Colors.grey;
    } else if (s.running && s.ours) {
      state = 'Running';
      color = Colors.green;
    } else if (!s.stopped && !s.ours) {
      state = 'Another server is already running on this computer.';
      color = Colors.orange;
    } else if (!s.stopped) {
      state = 'Partly running. Stop the server, then start it again.';
      color = Colors.orange;
    } else {
      state = 'Stopped';
      color = Colors.grey;
    }
    final canStart = _bundled &&
        _busy.isEmpty &&
        s != null &&
        (s.stopped || (s.ours && !s.running));
    final canStop = _busy.isEmpty && s != null && s.ours && !s.stopped;

    return _Card(title: 'Host a server', children: [
      _text(
          'Run your own ID and relay server on this computer. Your devices then connect through it instead of a public server.'),
      if (!_bundled)
        _text('This build of PcLink does not include the server programs.',
            color: Colors.red)
      else ...[
        Row(children: [
          Icon(Icons.circle, size: 12, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(translate(state))),
        ]).marginOnly(left: _kContentHMargin, top: 6),
        if (_error.isNotEmpty) _text(_error, color: Colors.red),
        Wrap(spacing: 10, runSpacing: 6, children: [
          ElevatedButton(
            onPressed: canStart
                ? () => _run('Starting...', () => ServerHost.start(_appName))
                : null,
            child: Text(translate('Start server'))
                .marginSymmetric(horizontal: 15),
          ),
          ElevatedButton(
            onPressed: canStop
                ? () => _run('Stopping...', () async {
                      await ServerHost.stop(_appName);
                      return null;
                    })
                : null,
            child:
                Text(translate('Stop server')).marginSymmetric(horizontal: 15),
          ),
          OutlinedButton(
            onPressed: _openFolder,
            child: Text(translate('Open server folder'))
                .marginSymmetric(horizontal: 15),
          ),
        ]).marginOnly(left: _kContentHMargin, top: 6),
        _text(
            'The server keeps running after you close the app, until you stop it here or restart the computer.',
            color: Colors.grey,
            size: 13),
      ],
    ]);
  }

  Widget _devicesCard(BuildContext context, String key) {
    final address = _shareAddress;
    final shareCode = ServerConfig(idServer: address, key: key).encode();
    final usedHere = _usedHere();
    return _Card(title: 'Connect your devices', children: [
      if (_addresses.isEmpty)
        _text('No network address found on this computer.', color: Colors.red)
      else
        Row(children: [
          SizedBox(width: 120, child: Text('${translate('Local address')}:')),
          Expanded(
            child: ComboBox(
              keys: _addresses,
              values: _addresses,
              initialKey: _address,
              onChanged: (v) => setState(() => _address = v),
            ),
          ),
        ]).marginOnly(left: _kContentHMargin),
      Row(children: [
        SizedBox(width: 120, child: Text('${translate('Public address')}:')),
        Expanded(
          child: TextField(
            controller: _publicController,
            decoration: InputDecoration(
              isDense: true,
              hintText: translate('Optional: public IP address or domain'),
            ),
            onChanged: (v) {
              bind.mainSetLocalOption(
                  key: _kPublicAddressOption, value: v.trim());
              setState(() {});
            },
          ).workaroundFreezeLinuxMint(),
        ),
      ]).marginOnly(left: _kContentHMargin, top: 6),
      Row(children: [
        SizedBox(width: 120, child: Text('${translate('Key')}:')),
        Expanded(
          child: SelectableText(key,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
        ),
        IconButton(
          icon: const Icon(Icons.copy, size: 18),
          tooltip: translate('Copy'),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: key));
            showToast(translate('Copied'));
          },
        ),
      ]).marginOnly(left: _kContentHMargin, top: 6),
      Wrap(spacing: 10, runSpacing: 6, children: [
        if (usedHere)
          OutlinedButton(
            onPressed: () => _useServer(ServerConfig(),
                'This computer now uses the default server.'),
            child: Text(translate('Use the default server again'))
                .marginSymmetric(horizontal: 15),
          )
        else
          ElevatedButton(
            onPressed: address.isEmpty
                ? null
                : () => _useServer(ServerConfig(idServer: address, key: key),
                    'This computer now uses this server.'),
            child: Text(translate('Use this server on this computer'))
                .marginSymmetric(horizontal: 15),
          ),
        ElevatedButton(
          onPressed: address.isEmpty
              ? null
              : () {
                  Clipboard.setData(ClipboardData(text: shareCode));
                  showToast(translate('Copied'));
                },
          child: Text(translate('Copy settings for other devices'))
              .marginSymmetric(horizontal: 15),
        ),
      ]).marginOnly(left: _kContentHMargin, top: 6),
      if (usedHere) _text('This computer uses this server.', color: Colors.green),
      if (address.isNotEmpty)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Text(
              translate(
                  'On another device, open Settings > Network > ID/Relay server and click Import server config after copying the settings, or scan this code with the mobile app.'),
              style: const TextStyle(fontSize: 13),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 120,
            height: 120,
            child: QrImageView(
              backgroundColor: Colors.white,
              data: 'config=$shareCode',
              version: QrVersions.auto,
              size: 120,
              gapless: false,
            ),
          ),
        ]).marginOnly(left: _kContentHMargin, top: 6),
    ]);
  }

  Widget _internetCard(BuildContext context) {
    return _Card(title: 'Reach it from the internet', children: [
      _text(
          'Devices on your local network can connect right away. To connect from elsewhere, forward these ports on your router to this computer, enter your public IP address or domain name above, and use those settings on every device, this one included:'),
      SelectableText('TCP 21115-21119, UDP 21116',
              style: const TextStyle(fontFamily: 'monospace'))
          .marginOnly(left: _kContentHMargin, top: 4),
      if (isWindows)
        _text(
            'Windows may ask whether to allow hbbs and hbbr through the firewall. Allow them so other devices can connect.',
            color: Colors.grey,
            size: 13),
      if (isLinux)
        _text(
            'If a firewall is on, open the same ports, for example with: sudo ufw allow 21115:21119/tcp && sudo ufw allow 21116/udp',
            color: Colors.grey,
            size: 13),
    ]);
  }
}
