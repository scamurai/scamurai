import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../filter/whitelist.dart';

/// The trusted senders and websites, for the screens. Tells them when the
/// user changes the list.
class WhitelistController extends ChangeNotifier {
  /// Creates the controller on [store]. Call [load] once.
  WhitelistController(this._store, {AssetBundle? assets})
    : _assets = assets ?? rootBundle;

  final PersonalWhitelistStore _store;
  final AssetBundle _assets;
  BundledWhitelist _bundled = const BundledWhitelist();

  /// The list, or null until it is loaded.
  Whitelist? get whitelist => _whitelist;
  Whitelist? _whitelist;

  /// Reads the bundled list and the user's own.
  Future<void> load() async {
    try {
      _bundled = BundledWhitelist.fromJson(
        await _assets.loadString(BundledWhitelist.sendersAsset),
        await _assets.loadString(BundledWhitelist.websitesAsset),
      );
      await _refresh();
    } on Object catch (e) {
      debugPrint('SafeSMS: loading the whitelist failed: $e');
    }
  }

  /// Trusts [sender]; see [PersonalWhitelistStore.addSender].
  Future<bool> addSender(String sender) =>
      _change(() => _store.addSender(sender));

  /// Trusts the website in [input]; see [PersonalWhitelistStore.addWebsite].
  Future<bool> addWebsite(String input) =>
      _change(() => _store.addWebsite(input));

  /// Stops trusting [sender].
  Future<void> removeSender(String sender) =>
      _change(() => _store.removeSender(sender));

  /// Stops trusting [website].
  Future<void> removeWebsite(String website) =>
      _change(() => _store.removeWebsite(website));

  Future<T> _change<T>(Future<T> Function() change) async {
    final result = await change();
    await _refresh();
    return result;
  }

  Future<void> _refresh() async {
    _whitelist = Whitelist(_bundled, await _store.read());
    notifyListeners();
  }
}

/// Gives every screen under it the [WhitelistController].
class WhitelistScope extends InheritedNotifier<WhitelistController> {
  /// Provides [controller] to [child].
  const WhitelistScope({
    super.key,
    required WhitelistController? controller,
    required super.child,
  }) : super(notifier: controller);

  /// The controller, or null when the app runs without one (sample data).
  /// The calling widget rebuilds when the list changes.
  static WhitelistController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<WhitelistScope>()
      ?.notifier;
}
