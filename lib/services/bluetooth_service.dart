import 'package:flutter/services.dart';

class ChainPacket {
  final String type;
  final String chain;
  final String payload;

  ChainPacket({
    required this.type,
    required this.chain,
    required this.payload,
  });
}

class SendProgress {
  final String filename;
  final int bytesSent;
  final int totalBytes;
  final int percent; // 0–100

  SendProgress({
    required this.filename,
    required this.bytesSent,
    required this.totalBytes,
    required this.percent,
  });
}

class BluetoothService {
  static const platform = MethodChannel('bluetooth_channel');

  String myDeviceName = 'Me';

  // Callbacks — set by UI
  Function(ChainPacket)? _onChainPacket;
  Function(SendProgress)? _onSendProgress;
  Function(String)? _onSendComplete;
  Function(String)? _onDebugLog;

  BluetoothService() {
    platform.setMethodCallHandler(_handleNativeCall);
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onChainMessage':
        final args = call.arguments as Map;
        _onChainPacket?.call(ChainPacket(
          type: 'MSG',
          chain: args['chain'],
          payload: args['message'],
        ));
        break;

      case 'onChainFile':
        final args = call.arguments as Map;
        _onChainPacket?.call(ChainPacket(
          type: 'FILE',
          chain: args['chain'],
          payload: args['savedPath'],
        ));
        break;

      case 'onSendProgress':
        final args = call.arguments as Map;
        _onSendProgress?.call(SendProgress(
          filename: args['filename'],
          bytesSent: args['bytesSent'],
          totalBytes: args['totalBytes'],
          percent: args['progress'],
        ));
        break;

      case 'onSendComplete':
        final args = call.arguments as Map;
        _onSendComplete?.call(args['filename']);
        break;

      case 'onDebugLog':
        _onDebugLog?.call(call.arguments as String);
        break;
    }
  }

  void setChainListener(Function(ChainPacket) cb) => _onChainPacket = cb;
  void setProgressListener(Function(SendProgress) cb) => _onSendProgress = cb;
  void setCompleteListener(Function(String) cb) => _onSendComplete = cb;
  void setDebugListener(Function(String) cb) => _onDebugLog = cb;

  Future<List<dynamic>> getPairedDevices() async {
    final devices = await platform.invokeMethod('getPairedDevices');
    try {
      final name = await platform.invokeMethod('getLocalName');
      myDeviceName = name ?? 'Me';
    } catch (_) {}
    return devices;
  }

  Future<void> connectDevice(String address) async {
    await platform.invokeMethod('connectDevice', {"address": address});
  }

  Future<void> disconnect() async {
    await platform.invokeMethod('disconnect');
  }

  Future<void> sendMessage(String msg) async {
    await platform.invokeMethod('sendChainMessage', {
      "chain": myDeviceName,
      "message": msg,
    });
  }

  Future<void> sendFile(String path) async {
    await platform.invokeMethod('sendChainFile', {
      "chain": myDeviceName,
      "path": path,
    });
  }

  Future<void> forwardMessage(ChainPacket packet) async {
    await platform.invokeMethod('sendChainMessage', {
      "chain": '${packet.chain}→$myDeviceName',
      "message": packet.payload,
    });
  }

  Future<void> forwardFile(ChainPacket packet) async {
    await platform.invokeMethod('forwardChainFile', {
      "chain": '${packet.chain}→$myDeviceName',
      "filename": packet.payload.split('/').last,
    });
  }
}