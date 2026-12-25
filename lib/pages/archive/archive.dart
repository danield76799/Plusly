import 'package:flutter/material.dart';

import 'package:matrix/matrix.dart';

import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/pages/archive/archive_view.dart';
import 'package:Pulsly/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:Pulsly/widgets/future_loading_dialog.dart';
import 'package:Pulsly/widgets/matrix.dart';

class Archive extends StatefulWidget {
  const Archive({super.key});

  @override
  ArchiveController createState() => ArchiveController();
}

class ArchiveController extends State<Archive> {
  // Eenvoudige in-memory cache per client zodat heropenen van het Archief
  // direct toont zonder opnieuw een volledige initial /sync te wachten.
  static final Map<String, List<ArchivedRoom>> _cachedArchiveByUser = {};

  // Met timeline per kamer (loadArchiveWithTimeline): openen uit het archief
  // hergebruikt die timeline i.p.v. opnieuw laden (upstream FluffyChat).
  List<ArchivedRoom> archive = [];
  Future<List<ArchivedRoom>>? _archiveFuture;

  Future<List<ArchivedRoom>> getArchive(BuildContext context) {
    final existing = _archiveFuture;
    if (existing != null) return existing;

    final client = Matrix.of(context).client;
    final userKey = client.userID ?? '';
    final cached = _cachedArchiveByUser[userKey];
    if (cached != null) {
      archive = List<ArchivedRoom>.from(cached);
      return _archiveFuture = Future.value(archive);
    }

    return _archiveFuture = client.loadArchiveWithTimeline().then((loaded) {
      archive = List<ArchivedRoom>.from(loaded);
      _cachedArchiveByUser[userKey] = List<ArchivedRoom>.from(loaded);
      return archive;
    });
  }

  Future<void> refreshArchive() async {
    final client = Matrix.of(context).client;
    final userKey = client.userID ?? '';
    final loaded = await client.loadArchiveWithTimeline();
    if (!mounted) return;
    setState(() {
      archive = List<ArchivedRoom>.from(loaded);
      _cachedArchiveByUser[userKey] = List<ArchivedRoom>.from(loaded);
      _archiveFuture = Future.value(archive);
    });
  }

  void retryArchive() {
    setState(() {
      _archiveFuture = null;
    });
  }

  void forgetRoomAction(int i) async {
    final userKey = Matrix.of(context).client.userID ?? '';
    await showFutureLoadingDialog(
      context: context,
      future: () async {
        Logs().v('Forget room ${archive[i].room.getLocalizedDisplayname()}');
        await archive[i].room.forget();
        archive.removeAt(i);
        _cachedArchiveByUser[userKey] = List<ArchivedRoom>.from(archive);
      },
    );
    setState(() {});
  }

  void forgetAllAction() async {
    final archive = this.archive;
    final client = Matrix.of(context).client;
    final userKey = client.userID ?? '';
    if (archive.isEmpty) return;
    if (await showOkCancelAlertDialog(
          useRootNavigator: false,
          context: context,
          title: L10n.of(context).areYouSure,
          okLabel: L10n.of(context).yes,
          cancelLabel: L10n.of(context).cancel,
          message: L10n.of(context).clearArchive,
        ) !=
        OkCancelResult.ok) {
      return;
    }
    await showFutureLoadingDialog(
      context: context,
      future: () async {
        while (archive.isNotEmpty) {
          Logs().v(
            'Forget room ${archive.last.room.getLocalizedDisplayname()}',
          );
          await archive.last.room.forget();
          archive.removeLast();
        }
      },
    );
    client.clearArchivesFromCache();
    _cachedArchiveByUser.remove(userKey);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => ArchiveView(this);
}
