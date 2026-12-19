import 'dart:async';

import 'package:flutter/material.dart';

import 'package:collection/collection.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:matrix/matrix.dart';

import 'package:Pulsly/config/app_config.dart';
import 'package:Pulsly/config/setting_keys.dart';
import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/utils/file_selector.dart';
import 'package:Pulsly/utils/check_updates.dart' as check_updates;
import 'package:Pulsly/utils/platform_infos.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_modal_action_popup.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_text_input_dialog.dart';
import 'package:Pulsly/widgets/future_loading_dialog.dart';
import '../../widgets/matrix.dart';
import 'settings_view.dart';

class Settings extends StatefulWidget {
  const Settings({super.key});

  @override
  SettingsController createState() => SettingsController();
}

class SettingsController extends State<Settings> {
  Future<String?>? aboutFuture;
  bool isQueryingAbout = false;

  // Uri? bannerUrl;
  Future<String?>? bannerFuture;
  bool isQueryingBanner = false;
  bool hasBanner = false;

  bool? crossSigningCached;
  bool? showChatBackupBanner;

  bool get isRecoveryActive => showChatBackupBanner == false;

  Future<String?> _getAbout() async {
    final client = Matrix.of(context).client;
    try {
      final aboutResponse = await client.getProfileField(
        client.userID!,
        AppConfig.aboutProfileField,
      );
      if (aboutResponse.containsKey(AppConfig.aboutProfileField) &&
          aboutResponse[AppConfig.aboutProfileField] is String &&
          aboutResponse[AppConfig.aboutProfileField].toString().length <= 256) {
        return aboutResponse[AppConfig.aboutProfileField].toString();
      }
    } catch (ex) {
      Logs().e("Failed to query About field", ex);
    }
    return null;
  }

  Future<String?> _getBanner() async {
    final client = Matrix.of(context).client;
    try {
      final bannerResponse = await client.getProfileField(
        client.userID!,
        AppConfig.bannerProfileField,
      );
      if (bannerResponse.containsKey((AppConfig.bannerProfileField)) &&
          bannerResponse[AppConfig.bannerProfileField] is String &&
          bannerResponse[AppConfig.bannerProfileField].toString().startsWith(
            'mxc://',
          )) {
        hasBanner = true;
        return bannerResponse.tryGet<String>(AppConfig.bannerProfileField);
      }
    } catch (ex) {
      Logs().e("Failed to query banner field", ex);
    }
    hasBanner = false;
    return null;
  }
  // bool aboutUpdated = false;

  Future<Profile>? profileFuture;
  Profile? cachedProfile; // Cache om flickering te voorkomen

  void updateProfile() => setState(() {
    // profileUpdated = true;
    profileFuture = null;
    cachedProfile = null;
  });

  void updateAbout() => setState(() {
    // aboutUpdated = true;
    aboutFuture = null;
  });

  void updateBanner() => setState(() {
    bannerFuture = null;
  });

  void setAboutAction() async {
    final about = await aboutFuture;
    if (!mounted) return;
    final input = await showTextInputDialog(
      useRootNavigator: false,
      context: context,
      title: L10n.of(context).editAbout,
      message: L10n.of(context).editAboutDescription,
      okLabel: L10n.of(context).ok,
      cancelLabel: L10n.of(context).cancel,
      initialText: about ?? "",
      hintText: L10n.of(context).aboutExample,
      maxLength: 256,
      maxLines: 1,
    );
    if (!mounted) return;
    if (input == null) return;
    final matrix = Matrix.of(context);
    final success = await showFutureLoadingDialog(
      context: context,
      future: () => matrix.client.setProfileField(
        matrix.client.userID!,
        'xyz.extera.about',
        {'xyz.extera.about': input},
      ),
    );
    if (!mounted) return;
    if (success.error == null) {
      updateAbout();
    }
  }

  void setCheckForUpdates(bool newValue) {
    AppSettings.checkForUpdates.setItem(newValue);
    setState(() {});
  }

  void setDisplaynameAction() async {
    final profile = await profileFuture;
    if (!mounted) return;
    final input = await showTextInputDialog(
      useRootNavigator: false,
      context: context,
      title: L10n.of(context).editDisplayname,
      okLabel: L10n.of(context).ok,
      cancelLabel: L10n.of(context).cancel,
      initialText:
          profile?.displayName ?? Matrix.of(context).client.userID!.localpart,
    );
    if (!mounted) return;
    if (input == null) return;
    final matrix = Matrix.of(context);
    final success = await showFutureLoadingDialog(
      context: context,
      future: () => matrix.client.setProfileField(
        matrix.client.userID!,
        'displayname',
        {'displayname': input},
      ),
    );
    if (!mounted) return;
    if (success.error == null) {
      updateProfile();
    }
  }

  void logoutAction() async {
    if (await showOkCancelAlertDialog(
          useRootNavigator: false,
          context: context,
          title: L10n.of(context).areYouSureYouWantToLogout,
          message: L10n.of(context).noBackupWarning,
          isDestructive: false,
          okLabel: L10n.of(context).logout,
          cancelLabel: L10n.of(context).cancel,
        ) !=
        OkCancelResult.ok) {
      return;
    }
    if (!mounted) return;
    final matrix = Matrix.of(context);
    await showFutureLoadingDialog(
      context: context,
      future: () async {
        // EERST de pushers van dit toestel weghalen: na de logout is de
        // token ongeldig en blijft de pusher eeuwig op de homeserver
        // staan (gemeten: 161/161 payloads naar een verwijderd account).
        await matrix.backgroundPush?.verwijderPushersVoorLogout(
          matrix.client,
        );
        return matrix.client.logout();
      },
    );
  }

  void setAvatarAction() async {
    final profile = await profileFuture;
    if (!mounted) return;
    final actions = [
      if (PlatformInfos.isMobile)
        AdaptiveModalAction(
          value: AvatarAction.camera,
          label: L10n.of(context).openCamera,
          isDefaultAction: true,
          icon: const Icon(Icons.camera_alt_outlined),
        ),
      AdaptiveModalAction(
        value: AvatarAction.file,
        label: L10n.of(context).openGallery,
        icon: const Icon(Icons.photo_outlined),
      ),
      if (profile?.avatarUrl != null)
        AdaptiveModalAction(
          value: AvatarAction.remove,
          label: L10n.of(context).removeYourAvatar,
          isDestructive: true,
          icon: const Icon(Icons.delete_outlined),
        ),
    ];
    final action = actions.length == 1
        ? actions.single.value
        : await showModalActionPopup<AvatarAction>(
            context: context,
            title: L10n.of(context).changeYourAvatar,
            cancelLabel: L10n.of(context).cancel,
            actions: actions,
          );
    if (!mounted) return;
    if (action == null) return;
    final matrix = Matrix.of(context);
    if (action == AvatarAction.remove) {
      final success = await showFutureLoadingDialog(
        context: context,
        future: () => matrix.client.setAvatar(null),
      );
      if (success.error == null) {
        updateProfile();
      }
      return;
    }
    MatrixFile file;
    if (PlatformInfos.isMobile) {
      final result = await ImagePicker().pickImage(
        source: action == AvatarAction.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        imageQuality: 50,
      );
      if (result == null) return;
      file = MatrixFile(bytes: await result.readAsBytes(), name: result.path);
    } else {
      final result = await selectFiles(context, type: FileType.image);
      final pickedFile = result.firstOrNull;
      if (pickedFile == null) return;
      file = MatrixFile(
        bytes: await pickedFile.readAsBytes(),
        name: pickedFile.name,
      );
    }
    if (!mounted) return;
    final success = await showFutureLoadingDialog(
      context: context,
      future: () => matrix.client.setAvatar(file),
    );
    if (!mounted) return;
    if (success.error != null) {
      Logs().e('Avatar upload failed', success.error);
      return;
    }
    updateProfile();
  }

  void setBannerAction() async {
    final bannerUrl = await bannerFuture;
    if (!mounted) return;
    final actions = [
      if (PlatformInfos.isMobile)
        AdaptiveModalAction(
          value: AvatarAction.camera,
          label: L10n.of(context).openCamera,
          isDefaultAction: true,
          icon: const Icon(Icons.camera_alt_outlined),
        ),
      AdaptiveModalAction(
        value: AvatarAction.file,
        label: L10n.of(context).openGallery,
        icon: const Icon(Icons.photo_outlined),
      ),
      if (bannerUrl != null)
        AdaptiveModalAction(
          value: AvatarAction.remove,
          label: L10n.of(context).clearBanner,
          isDestructive: true,
          icon: const Icon(Icons.delete_outlined),
        ),
    ];
    final action = actions.length == 1
        ? actions.single.value
        : await showModalActionPopup<AvatarAction>(
            context: context,
            title: L10n.of(context).changeYourBanner,
            cancelLabel: L10n.of(context).cancel,
            actions: actions,
          );
    if (!mounted) return;
    if (action == null) return;
    final matrix = Matrix.of(context);
    if (action == AvatarAction.remove) {
      final success = await showFutureLoadingDialog(
        context: context,
        future: () => matrix.client.deleteProfileField(
          matrix.client.userID!,
          AppConfig.bannerProfileField,
        ),
      );
      if (success.error == null) {
        updateBanner();
      }
      return;
    }
    MatrixFile file;
    if (PlatformInfos.isMobile) {
      final result = await ImagePicker().pickImage(
        source: action == AvatarAction.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        imageQuality: 50,
      );
      if (result == null) return;
      file = MatrixFile(bytes: await result.readAsBytes(), name: result.path);
    } else {
      final result = await selectFiles(context, type: FileType.image);
      final pickedFile = result.firstOrNull;
      if (pickedFile == null) return;
      file = MatrixFile(
        bytes: await pickedFile.readAsBytes(),
        name: pickedFile.name,
      );
    }
    if (!mounted) return;
    final success = await showFutureLoadingDialog(
      context: context,
      future: () async {
        final url = await matrix.client.uploadContent(
          file.bytes,
          filename: file.name,
          contentType: file.mimeType,
        );
        await matrix.client.setProfileField(
          matrix.client.userID!,
          AppConfig.bannerProfileField,
          {AppConfig.bannerProfileField: url.toString()},
        );
      },
    );
    if (success.error == null) {
      updateBanner();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => checkBootstrap());
  }

  void checkBootstrap() async {
    final client = Matrix.of(context).client;
    if (!client.encryptionEnabled) return;
    await client.accountDataLoading;
    await client.userDeviceKeysLoading;
    if (client.prevBatch == null) {
      await client.onSync.stream.first;
    }
    final crossSigning =
        await client.encryption?.crossSigning.isCached() ?? false;
    final needsBootstrap =
        (client.encryption?.keyManager.isCached() ?? false) == false ||
        (client.encryption?.crossSigning.enabled ?? false) == false ||
        !crossSigning;
    final isUnknownSession = client.isUnknownSession;
    if (!mounted) return;
    setState(() {
      showChatBackupBanner = needsBootstrap || isUnknownSession;
    });
  }

  void firstRunBootstrapAction([dynamic _]) async {
    if (showChatBackupBanner != true) {
      showOkAlertDialog(
        context: context,
        title: L10n.of(context).chatBackup,
        message: L10n.of(context).onlineKeyBackupEnabled,
        okLabel: L10n.of(context).close,
      );
      return;
    }
    await context.push('/backup');
    checkBootstrap();
  }

  void setRecoveryPhraseAction() async {
    final matrix = Matrix.of(context);
    if (matrix.client.encryption == null) {
      await showOkAlertDialog(
        context: context,
        title: 'Encryption not active',
        message:
            'E2EE is not enabled on this account. Recovery key cannot be used.',
        okLabel: L10n.of(context).ok,
      );
      return;
    }

    final recoveryKey = await showTextInputDialog(
      useRootNavigator: false,
      context: context,
      title: 'Recovery Key',
      message: 'Voer je recovery key in om je chats te decrypteren',
      okLabel: L10n.of(context).ok,
      cancelLabel: L10n.of(context).cancel,
      obscureText: true,
      maxLines: 3,
    );
    if (recoveryKey == null || recoveryKey.isEmpty) return;
    if (!mounted) return;

    await showFutureLoadingDialog(
      context: context,
      future: () async {
        final bootstrap = matrix.client.encryption!.bootstrap();
        bootstrap.useExistingSsss(true);
        if (bootstrap.newSsssKey == null) {
          throw Exception(
            'Geen recovery key gevonden in je account. Is E2EE ingesteld?',
          );
        }
        await bootstrap.newSsssKey!.unlock(keyOrPassphrase: recoveryKey);
        await bootstrap.openExistingSsss();
        Logs().d('SSSS unlocked via settings');
        if (bootstrap.encryption.crossSigning.enabled) {
          await bootstrap.client.encryption!.crossSigning.selfSign(
            recoveryKey: recoveryKey,
          );
          Logs().d('Successful selfsigned via settings');
        }
      },
    );
  }

  void checkForUpdates() {
    check_updates.checkForUpdates(context);
  }

  @override
  Widget build(BuildContext context) {
    final client = Matrix.of(context).client;
    profileFuture ??= client.getProfileFromUserId(client.userID!).then((profile) {
      cachedProfile = profile; // Cache het resultaat
      return profile;
    });
    aboutFuture ??= _getAbout();
    bannerFuture ??= _getBanner();

    return SettingsView(this);
  }
}

enum AvatarAction { camera, file, remove }
