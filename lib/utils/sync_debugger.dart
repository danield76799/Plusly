import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:matrix/matrix.dart';

class SyncDebugger {
  static final SyncDebugger _instance = SyncDebugger._internal();
  factory SyncDebugger() => _instance;
  SyncDebugger._internal();

  static const int _maxLogs = 100;

  final List<Map<String, dynamic>> _syncLogs = [];
  StreamSubscription? _syncSub;
  StreamSubscription? _syncUpdateSub;
  Timer? _connectionTimer;
  bool _isMonitoring = false;

  List<Map<String, dynamic>> get syncLogs => List.unmodifiable(_syncLogs);

  void _addLog(Map<String, dynamic> log) {
    _syncLogs.add(log);
    if (_syncLogs.length > _maxLogs) {
      _syncLogs.removeRange(0, _syncLogs.length - _maxLogs);
    }
  }

  void startMonitoring(Client client) {
    if (_isMonitoring) return;
    _isMonitoring = true;

    Logs().i('[SyncDebugger] Starting sync monitoring for ${client.userID}');

    // Monitor sync status
    _syncSub = client.onSyncStatus.stream.listen((status) {
      _addLog({
        'timestamp': DateTime.now().toIso8601String(),
        'type': 'sync_status',
        'status': status.toString(),
        'userId': client.userID,
      });
      Logs().i('[SyncDebugger] Sync status: $status');
    });

    // Monitor sync errors
    _syncUpdateSub = client.onSync.stream.listen(
      (syncUpdate) {
        _addLog({
          'timestamp': DateTime.now().toIso8601String(),
          'type': 'sync_update',
          'nextBatch': syncUpdate.nextBatch,
          'rooms': syncUpdate.rooms != null
              ? [
                  ...?syncUpdate.rooms!.join?.keys,
                  ...?syncUpdate.rooms!.invite?.keys,
                  ...?syncUpdate.rooms!.leave?.keys,
                  ...?syncUpdate.rooms!.knock?.keys,
                ].join(', ')
              : 'none',
          'userId': client.userID,
        });
        Logs().i('[SyncDebugger] Sync update received, nextBatch: ${syncUpdate.nextBatch}');
      },
      onError: (error, stackTrace) {
        _addLog({
          'timestamp': DateTime.now().toIso8601String(),
          'type': 'sync_error',
          'error': error.toString(),
          'stackTrace': stackTrace.toString(),
          'userId': client.userID,
        });
        Logs().e('[SyncDebugger] Sync error!', error, stackTrace);
      },
    );

    // Monitor connection state
    _connectionTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      if (!_isMonitoring) {
        timer.cancel();
        return;
      }

      _addLog({
        'timestamp': DateTime.now().toIso8601String(),
        'type': 'connection_check',
        'isLoggedIn': client.isLogged(),
        'backgroundSync': 'N/A', // backgroundSync not available in this SDK version
        'syncPresence': client.syncPresence.toString(),
        'userId': client.userID,
      });
      Logs().i('[SyncDebugger] Connection check - loggedIn: ${client.isLogged()}');
    });
  }

  void stopMonitoring() {
    _isMonitoring = false;
    _syncSub?.cancel();
    _syncSub = null;
    _syncUpdateSub?.cancel();
    _syncUpdateSub = null;
    _connectionTimer?.cancel();
    _connectionTimer = null;
    Logs().i('[SyncDebugger] Stopped sync monitoring');
  }

  void clearLogs() {
    _syncLogs.clear();
  }

  String getLogsAsText() {
    return _syncLogs.map((log) => 
      '[${log['timestamp']}] ${log['type']}: ${log.entries.where((e) => e.key != 'timestamp' && e.key != 'type').map((e) => '${e.key}=${e.value}').join(', ')}'
    ).join('\n');
  }
}

class SyncDebugScreen extends StatefulWidget {
  final Client client;

  const SyncDebugScreen({super.key, required this.client});

  @override
  State<SyncDebugScreen> createState() => _SyncDebugScreenState();
}

class _SyncDebugScreenState extends State<SyncDebugScreen> {
  final SyncDebugger _debugger = SyncDebugger();

  @override
  void initState() {
    super.initState();
    _debugger.startMonitoring(widget.client);
  }

  @override
  void dispose() {
    _debugger.stopMonitoring();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sync Debug'),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy),
            onPressed: () {
              final logs = _debugger.getLogsAsText();
              Clipboard.setData(ClipboardData(text: logs));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Logs copied to clipboard')),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.delete),
            onPressed: () {
              _debugger.clearLogs();
              setState(() {});
            },
          ),
        ],
      ),
      body: StreamBuilder(
        stream: Stream.periodic(const Duration(seconds: 1)),
        builder: (context, snapshot) {
          final logs = _debugger.syncLogs;
          if (logs.isEmpty) {
            return const Center(child: Text('No sync logs yet...'));
          }

          return ListView.builder(
            reverse: true,
            itemCount: logs.length,
            itemBuilder: (context, index) {
              final log = logs[logs.length - 1 - index];
              final color = _getLogColor(log['type'] as String);

              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: color.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            log['type'] as String,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          log['timestamp']?.toString().substring(11, 19) ?? '',
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...log.entries.where((e) => 
                      e.key != 'timestamp' && e.key != 'type'
                    ).map((e) => Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        '${e.key}: ${e.value}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    )),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Color _getLogColor(String type) {
    switch (type) {
      case 'sync_error':
        return Colors.red;
      case 'sync_status':
        return Colors.blue;
      case 'sync_update':
        return Colors.green;
      case 'connection_check':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }
}