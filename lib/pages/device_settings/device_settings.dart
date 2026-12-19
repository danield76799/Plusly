import 'package:async/async.dart' as async show Result;
import 'package:flutter/material.dart';

import 'package:collection/collection.dart' show IterableExtension;
import 'package:matrix/encryption/utils/key_verification.dart';
import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher_string.dart';

import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/pages/device_settings/device_settings_view.dart';
import 'package:Pulsly/pages/key_verification/key_verification_dialog.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_text_input_dialog.dart';
import 'package:Pulsly/widgets/future_loading_dialog.dart';
import '../../widgets/matrix.dart';

class DevicesSettings extends StatefulWidget {
  const DevicesSettings({super.key});

  @override
  DevicesSettingsController createState() => DevicesSettingsController();
}

class DevicesSettingsController extends State<DevicesSettings>
    with WidgetsBindingObserver {
  List<Device>? devices;
  Future<bool> loadUserDevices(BuildContext context) async {
    if (devices != null) return true;
    devices = await Matrix.of(context).client.getDevices();
    return true;
  }

  void reload() => setState(() => devices = null);

  bool? chatBackupEnabled;

  /// Staat alleen tussen het openen en het sluiten van de externe
  /// accountpagina (mtux.nl/account). Zie [didChangeAppLifecycleState].
  bool _accountPageOpen = false;

  @override
  void initState() {
    WidgetsBinding.instance.addObserver(this);
    _checkChatBackup();
    super.initState();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// GEMETEN (05-12-2026): `launchUrlString` completeert op Android zodra
  /// de Custom Tab OPENT (UrlLauncher.java: startActivity, fire-and-forget)
  /// — niet bij sluiten. Een directe `reload()` na de await ververste de
  /// lijst dus terwijl de gebruiker nog in de accountpagina zat, en de
  /// verwijderingen stonden er daarna nog. De Flutter-activity resume't pas
  /// als de accountpagina wordt gesloten: dát is het moment om te verversen.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (!_accountPageOpen) return;
    _accountPageOpen = false;
    if (mounted) reload();
  }

  void _checkChatBackup() async {
    final client = Matrix.of(context).client;
    if (client.encryption?.keyManager.enabled == true) {
      if (await client.encryption?.keyManager.isCached() == false ||
          await client.encryption?.crossSigning.isCached() == false ||
          client.isUnknownSession && !mounted) {
        setState(() {
          chatBackupEnabled = false;
        });
        return;
      }
    }
  }

  void removeDevicesAction(List<Device> devices) async {
    final matrix = Matrix.of(context);
    final client = Matrix.of(context).client;

    // Check if server has external account management URL
    final wellKnown = await async.Result.capture(client.getWellknown());
    if (!mounted) return;
    final accountManageUrl = wellKnown.asValue?.value.additionalProperties
        .tryGetMap<String, Object?>('org.matrix.msc2965.authentication')
        ?.tryGet<String>('account');
    if (accountManageUrl != null) {
      // De verversing gebeurt NIET hier maar in
      // [didChangeAppLifecycleState]: op Android completeert de launch-
      // toekomst bij het openen van de pagina, niet bij sluiten.
      _accountPageOpen = true;
      final geopend = await launchUrlString(
        accountManageUrl,
        mode: LaunchMode.inAppBrowserView,
      );
      if (!geopend) {
        // Geen browser beschikbaar: er is niets geopend, dus geen vlag.
        _accountPageOpen = false;
      }
      return;
    }

    if (await showOkCancelAlertDialog(
          context: context,
          title: L10n.of(context).areYouSure,
          okLabel: L10n.of(context).remove,
          cancelLabel: L10n.of(context).cancel,
          message: L10n.of(context).removeDevicesDescription,
          isDestructive: true,
        ) ==
        OkCancelResult.cancel) {
      return;
    }
    if (!mounted) return;
    final deviceIds = <String>[];
    for (final userDevice in devices) {
      deviceIds.add(userDevice.deviceId);
    }

    await showFutureLoadingDialog(
      context: context,
      delay: false,
      future: () => matrix.client.uiaRequestBackground(
        (auth) => matrix.client.deleteDevices(deviceIds, auth: auth),
      ),
    );
    reload();
  }

  void renameDeviceAction(Device device) async {
    final client = Matrix.of(context).client;
    final displayName = await showTextInputDialog(
      context: context,
      title: L10n.of(context).changeDeviceName,
      okLabel: L10n.of(context).ok,
      cancelLabel: L10n.of(context).cancel,
      hintText: device.displayName,
    );
    if (!mounted) return;
    if (displayName == null) return;
    final success = await showFutureLoadingDialog(
      context: context,
      future: () =>
          client.updateDevice(device.deviceId, displayName: displayName),
    );
    if (success.error == null) {
      reload();
    }
  }

  void verifyDeviceAction(Device device) async {
    final consent = await showOkCancelAlertDialog(
      context: context,
      title: L10n.of(context).verifyOtherDevice,
      message: L10n.of(context).verifyOtherDeviceDescription,
      okLabel: L10n.of(context).ok,
      cancelLabel: L10n.of(context).cancel,
    );
    if (consent != OkCancelResult.ok) return;
    if (!mounted) return;
    final client = Matrix.of(context).client;
    final req = await client
        .userDeviceKeys[client.userID!]!
        .deviceKeys[device.deviceId]!
        .startVerification();
    if (!mounted) return;
    req.onUpdate = () {
      if ({
        KeyVerificationState.error,
        KeyVerificationState.done,
      }.contains(req.state)) {
        setState(() {});
      }
    };
    await KeyVerificationDialog(request: req).show(context);
  }

  void blockDeviceAction(Device device) async {
    final key = Matrix.of(context)
        .client
        .userDeviceKeys[Matrix.of(context).client.userID!]!
        .deviceKeys[device.deviceId]!;
    if (key.directVerified) {
      await key.setVerified(false);
    }
    await key.setBlocked(true);
    setState(() {});
  }

  void unblockDeviceAction(Device device) async {
    final key = Matrix.of(context)
        .client
        .userDeviceKeys[Matrix.of(context).client.userID!]!
        .deviceKeys[device.deviceId]!;
    await key.setBlocked(false);
    setState(() {});
  }

  bool _isOwnDevice(Device userDevice) =>
      userDevice.deviceId == Matrix.of(context).client.deviceID;

  Device? get thisDevice => devices!.firstWhereOrNull(_isOwnDevice);

  List<Device> get notThisDevice => List<Device>.from(devices!)
    ..removeWhere(_isOwnDevice)
    ..sort((a, b) => (b.lastSeenTs ?? 0).compareTo(a.lastSeenTs ?? 0));

  @override
  Widget build(BuildContext context) => DevicesSettingsView(this);
}
