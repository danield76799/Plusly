import 'dart:async';

import 'package:flutter/material.dart';

import 'package:matrix/matrix.dart';

import 'package:Pulsly/widgets/matrix.dart';

class PresenceBuilder extends StatefulWidget {
  final Widget Function(BuildContext context, CachedPresence? presence) builder;
  final String? userId;
  final Client? client;

  const PresenceBuilder({
    required this.builder,
    this.userId,
    this.client,
    super.key,
  });

  @override
  State<PresenceBuilder> createState() => _PresenceBuilderState();
}

class _PresenceBuilderState extends State<PresenceBuilder> {
  CachedPresence? _presence;
  StreamSubscription<CachedPresence>? _sub;

  void _updatePresence(CachedPresence? presence) {
    if (!mounted) return;
    if (_presence == presence) return;
    setState(() {
      _presence = presence;
    });
  }

  void _subscribe() {
    _sub?.cancel();
    _sub = null;
    final userId = widget.userId;
    if (userId == null) {
      _presence = null;
      return;
    }
    final client = widget.client ?? Matrix.of(context).client;
    client.fetchCurrentPresence(userId).then((p) {
      if (!mounted || widget.userId != userId) return;
      _updatePresence(p);
    });
    _sub = client.onPresenceChanged.stream
        .where((presence) => presence.userid == userId)
        .listen(_updatePresence);
  }

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  @override
  void didUpdateWidget(PresenceBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId || oldWidget.client != widget.client) {
      _presence = null;
      _subscribe();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _presence);
}
