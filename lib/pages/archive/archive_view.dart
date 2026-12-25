import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';
import 'package:matrix/matrix.dart';

import 'package:Pulsly/generated/l10n/l10n.dart';
import 'package:Pulsly/pages/archive/archive.dart';
import 'package:Pulsly/pages/chat_list/chat_list_item.dart';
import 'package:Pulsly/widgets/layouts/max_width_body.dart';

class ArchiveView extends StatelessWidget {
  final ArchiveController controller;

  const ArchiveView(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ArchivedRoom>>(
      future: controller.getArchive(context),
      builder: (BuildContext context, snapshot) => Scaffold(
        appBar: AppBar(
          leading: const Center(child: BackButton()),
          title: Text(L10n.of(context).archive),
          actions: [
            if (snapshot.data?.isNotEmpty ?? false)
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: TextButton.icon(
                  onPressed: controller.forgetAllAction,
                  label: Text(L10n.of(context).clearArchive),
                  icon: const Icon(Icons.cleaning_services_outlined),
                ),
              ),
          ],
        ),
        body: MaxWidthBody(
          withScrolling: false,
          child: Builder(
            builder: (BuildContext context) {
              if (snapshot.hasError) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        L10n.of(context).oopsSomethingWentWrong,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: controller.retryArchive,
                        icon: const Icon(Icons.refresh),
                        label: Text(L10n.of(context).tryToSendAgain),
                      ),
                    ],
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                );
              } else {
                if (controller.archive.isEmpty) {
                  return const Center(
                    child: Icon(Icons.archive_outlined, size: 80),
                  );
                }
                return RefreshIndicator.adaptive(
                  onRefresh: controller.refreshArchive,
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: controller.archive.length,
                    itemBuilder: (BuildContext context, int i) => ChatListItem(
                      controller.archive[i].room,
                      onForget: () => controller.forgetRoomAction(i),
                      onTap: () => context.go(
                        '/rooms/archive/${controller.archive[i].room.id}',
                        // Timeline gaat mee: de chat hergebruikt hem i.p.v.
                        // opnieuw laden. Type-check (geen cast): extra draagt
                        // elders shareItems.
                        extra: controller.archive[i].timeline,
                      ),
                    ),
                  ),
                );
              }
            },
          ),
        ),
      ),
    );
  }
}
