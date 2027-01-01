import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../filter/whitelist.dart';
import 'strings.dart';
import 'whitelist_scope.dart';
import 'widgets.dart';

/// A website from the link of an unknown sender, inside the app: the user can
/// look at it but not type in it (#234).
///
/// The name of the website always stands above the page. Typing works only on
/// a website of the trusted list. The page itself and its guards are in
/// `MiniBrowser.kt`; it asks this screen before it loads another website.
class MiniBrowserScreen extends StatefulWidget {
  /// Opens [uri]. An `http` link opens as `https`.
  const MiniBrowserScreen({super.key, required this.uri});

  /// The link that was tapped.
  final Uri uri;

  /// The type of the native view, and the start of its channel's name.
  static const viewType = 'safesms/browser';

  @override
  State<MiniBrowserScreen> createState() => _MiniBrowserScreenState();
}

class _MiniBrowserScreenState extends State<MiniBrowserScreen> {
  MethodChannel? _channel;

  /// Kept, because the page asks when this screen does not build.
  Whitelist? _whitelist;

  /// The website that shows now, or the one that was tapped.
  late String _host = widget.uri.host;
  bool _loading = true;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _whitelist = WhitelistScope.maybeOf(context)?.whitelist;
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  bool _mayType(String host) => _whitelist?.trustsWebsite(host) ?? false;

  void _onCreated(int id) {
    final channel = MethodChannel('${MiniBrowserScreen.viewType}/$id');
    channel.setMethodCallHandler(_onCall);
    _channel = channel;
    channel.invokeMethod<void>('open', {'url': '${widget.uri}'}).catchError((
      Object e,
    ) {
      // Without the link: it is part of a private message.
      debugPrint('SafeSMS: the mini browser failed: ${e.runtimeType}');
      if (mounted) setState(() => _failed = true);
    });
  }

  /// What the page reports. The answer to `visit` is whether the user may
  /// type on that website; the website loads only after an answer.
  Future<Object?> _onCall(MethodCall call) async {
    if (!mounted) return null;
    switch (call.method) {
      case 'visit':
        return _mayType(call.arguments as String);
      case 'loading':
        setState(() {
          _loading = true;
          _failed = false;
        });
      case 'started':
        setState(() {
          _host = call.arguments as String;
          _loading = true;
          _failed = false;
        });
      case 'finished':
        setState(() => _loading = false);
      case 'failed':
        setState(() {
          _loading = false;
          _failed = true;
        });
      case 'refused':
        final strings = Strings.of(context);
        setState(() => _loading = false);
        ScaffoldMessenger.of(context)
          ..removeCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                call.arguments == 'download'
                    ? strings.browserNoDownloads
                    : strings.browserNoApps,
              ),
            ),
          );
    }
    return null;
  }

  /// The phone's back button: the page before, or out of the browser.
  Future<void> _back() async {
    var wentBack = false;
    try {
      wentBack = await _channel?.invokeMethod<bool>('back') ?? false;
    } on Object catch (e) {
      debugPrint('SafeSMS: going back failed: ${e.runtimeType}');
    }
    if (!wentBack && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        // The page gets no keyboard, except on a trusted website.
        body: SafeArea(
          child: Column(
            children: [
              _Header(
                host: _host,
                mayType: _mayType(_host),
                onClose: () => Navigator.of(context).pop(),
              ),
              SizedBox(
                height: 4,
                child: _loading
                    ? LinearProgressIndicator(semanticsLabel: strings.loading)
                    : null,
              ),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Under the message, a page that failed is not shown.
                    ExcludeSemantics(
                      excluding: _failed,
                      child: AndroidView(
                        viewType: MiniBrowserScreen.viewType,
                        onPlatformViewCreated: _onCreated,
                      ),
                    ),
                    if (_failed)
                      ColoredBox(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        child: SingleChildScrollView(
                          child: EmptyState(
                            icon: Icons.public_off,
                            message: strings.openLinkFailed,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The name of the website, a close button, and that typing is blocked.
class _Header extends StatelessWidget {
  const _Header({
    required this.host,
    required this.mayType,
    required this.onClose,
  });

  final String host;
  final bool mayType;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    return ConstrainedBox(
      // A page can have a very long name. It must leave room for the page.
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.4,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GlassIconButton.icon(
              icon: Icons.close,
              label: strings.browserClose,
              onPressed: onClose,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: SingleChildScrollView(
                // Starts at the end: the end of the name says whose website
                // it is, as in bank.example.evil.example.
                reverse: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      // Said again when the page moves to another website.
                      liveRegion: true,
                      child: WebsiteName(host),
                    ),
                    if (!mayType)
                      Text(
                        strings.browserLookOnly,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
