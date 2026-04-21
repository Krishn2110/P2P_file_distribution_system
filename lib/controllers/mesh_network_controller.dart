import 'dart:io';
import 'dart:typed_data';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:nearby_connections/nearby_connections.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';

enum TransferStatus { Sent, Received, Forwarded }

class TransferHistoryItem {
  final String filename;
  final int sizeBytes; 
  final DateTime timestamp;
  final String deviceName;
  final TransferStatus status;

  TransferHistoryItem(this.filename, this.sizeBytes, this.timestamp, this.deviceName, this.status);
}

class MeshNetworkController extends ChangeNotifier {
  final Strategy strategy = Strategy.P2P_CLUSTER;
  
  // Unified device identity
  String userName = "Node_${DateTime.now().millisecondsSinceEpoch % 1000}";

  // Track discovered peers not yet connected. ID -> Name
  Map<String, String> discoveredEndpoints = {};

  // Track connected peers (Endpoint ID -> Connection Name)
  Map<String, String> connectedEndpoints = {}; 
  
  // Track received files to prevent infinite mesh loops
  Set<String> processedFilesHashes = {};

  // Track incoming/outgoing payload progress
  Map<int, PayloadTransferUpdate> payloadUpdates = {};
  
  // Maps payload ID to the metadata received: {filename, ttl}
  Map<int, Map<String, dynamic>> pendingFilesMap = {};
  Map<int, String> incomingFilesPaths = {};
  
  // Track outgoing files to show progress
  Map<int, String> outgoingFilesMap = {};

  // History system
  List<TransferHistoryItem> transferHistory = [];
  
  // Base initialization (Unified Mode)
  Future<void> initialize() async {
    await requestPermissions();
    await Nearby().stopAllEndpoints();
    await startServer();
    await startDiscovery();
  }

  Future<void> requestPermissions() async {
    if (!Platform.isAndroid) return;
    
    await [
      Permission.bluetooth,
      Permission.bluetoothAdvertise,
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
      Permission.location,
      Permission.nearbyWifiDevices,
      Permission.storage,
      Permission.manageExternalStorage,
    ].request();
  }

  // 10. Background Server (Auto Mode) 
  Future<void> startServer() async {
    try {
      await Nearby().startAdvertising(
        userName,
        strategy,
        onConnectionInitiated: _onConnectionInit,
        onConnectionResult: (id, status) {
          if (status == Status.CONNECTED) {
             notifyListeners();
          } else {
             connectedEndpoints.remove(id);
             notifyListeners();
          }
        },
        onDisconnected: (id) {
          connectedEndpoints.remove(id);
          notifyListeners();
        },
      );
      notifyListeners();
    } catch (e) {
      debugPrint('Error starting server: $e');
    }
  }

  Future<void> startDiscovery() async {
    try {
      await Nearby().startDiscovery(
        userName,
        strategy,
        onEndpointFound: (id, name, serviceId) async {
          discoveredEndpoints[id] = name;
          notifyListeners();
          // Auto-connect to form mesh
          await Nearby().requestConnection(
            userName,
            id,
            onConnectionInitiated: _onConnectionInit,
            onConnectionResult: (id, status) {
              if (status == Status.CONNECTED) {
                connectedEndpoints[id] = name;
                notifyListeners();
              } else {
                connectedEndpoints.remove(id);
              }
            },
            onDisconnected: (id) {
              connectedEndpoints.remove(id);
              notifyListeners();
            },
          );
        },
        onEndpointLost: (id) {
          discoveredEndpoints.remove(id);
          connectedEndpoints.remove(id);
          notifyListeners();
        },
      );
    } catch (e) {
      debugPrint('Error discovery: $e');
    }
  }
  
  void _onConnectionInit(String id, ConnectionInfo info) {
    connectedEndpoints[id] = info.endpointName;
    notifyListeners();
    
    Nearby().acceptConnection(
      id,
      onPayLoadRecieved: (endpointId, payload) {
        _onPayloadReceived(endpointId, payload);
      },
      onPayloadTransferUpdate: (endpointId, update) {
         _onPayloadTransferUpdate(endpointId, update);
      },
    );
  }

  void _onPayloadReceived(String endpointId, Payload payload) {
    if (payload.type == PayloadType.FILE) {
      incomingFilesPaths[payload.id] = payload.uri ?? "";
      _checkAndFinalizeFile(payload.id, endpointId);
    } else if (payload.type == PayloadType.BYTES) {
      String msg = String.fromCharCodes(payload.bytes!);
      if (msg.startsWith("META:")) {
        // Format: META:{payloadId}:{ttl}:{filename}
        List<String> parts = msg.split(':');
        if (parts.length >= 4) {
          int pyId = int.parse(parts[1]);
          int ttl = int.parse(parts[2]);
          String name = parts.sublist(3).join(":");
          pendingFilesMap[pyId] = {"filename": name, "ttl": ttl};
          _checkAndFinalizeFile(pyId, endpointId);
        }
      }
    }
    notifyListeners();
  }

  void _onPayloadTransferUpdate(String endpointId, PayloadTransferUpdate update) {
    payloadUpdates[update.id] = update;
    if (update.status == PayloadStatus.SUCCESS) {
       _checkAndFinalizeFile(update.id, endpointId);
       // Clean up outgoing tracker when done
       if (outgoingFilesMap.containsKey(update.id)) {
          outgoingFilesMap.remove(update.id);
       }
    } else if (update.status == PayloadStatus.CANCELED || update.status == PayloadStatus.FAILURE) {
       outgoingFilesMap.remove(update.id);
    }
    notifyListeners();
  }

  void _checkAndFinalizeFile(int pyId, String sourceEndpointId) async {
     // 1. Must have METADATA mapping
     if (!pendingFilesMap.containsKey(pyId)) return;
     // 2. Transfer must be SUCCESS
     if (!payloadUpdates.containsKey(pyId) || payloadUpdates[pyId]!.status != PayloadStatus.SUCCESS) return;
     // 3. Must have paths recorded
     if (!incomingFilesPaths.containsKey(pyId)) return;

     String originalFilename = pendingFilesMap[pyId]!["filename"];
     int currentTtl = pendingFilesMap[pyId]!["ttl"];
     String tempFilePath = incomingFilesPaths[pyId]!;
     
     try {
       // Requirement 6: File Storage System (/BluetoothSharing/Received/)
       String meshDirPath = '/storage/emulated/0/Download/BluetoothSharing/Received';
       Directory meshDirectory = Directory(meshDirPath);
       try {
         if (!await meshDirectory.exists()) await meshDirectory.create(recursive: true);
       } catch(e) {
         // Fallback if Scoped Storage permissions restrict root /Download modification despite manifest
         final ext = await getExternalStorageDirectory();
         if (ext != null) {
           meshDirPath = '${ext.path}/BluetoothSharing/Received';
           meshDirectory = Directory(meshDirPath);
           if (!await meshDirectory.exists()) await meshDirectory.create(recursive: true);
         }
       }
       
       final String newPath = '${meshDirectory.path}/$originalFilename';
       final File tempFile = File(tempFilePath);
       
       int fileSize = 0;
       if (await tempFile.exists()) {
          fileSize = await tempFile.length();
          await tempFile.copy(newPath);
       }

       // Requirement 7: Transfer History Loop
       String sender = connectedEndpoints[sourceEndpointId] ?? "Unknown";
       transferHistory.insert(0, TransferHistoryItem(originalFilename, fileSize, DateTime.now(), sender, TransferStatus.Received));
       
       // Clean up temporary maps
       pendingFilesMap.remove(pyId);
       incomingFilesPaths.remove(pyId);
       
       // Trigger mesh relay if TTL allows
       _forwardPayloadToOthers(originalFilename, newPath, sourceEndpointId, currentTtl);
       
       notifyListeners();
     } catch(e) {
       debugPrint("Finalize failed: $e");
     }
  }

  // Requirement 3, 4, 5: Mesh Distribution, Loop Prevention, TTL 
  Future<void> _forwardPayloadToOthers(String filename, String filePath, String sourceEndpointId, int currentTtl) async {
    String uniqueIdent = filename; 
    if (processedFilesHashes.contains(uniqueIdent)) return; 
    
    processedFilesHashes.add(uniqueIdent);

    // TTL Check
    int nextTtl = currentTtl - 1;
    if (nextTtl <= 0) return; // Stop sharing constraint hit

    bool forwarded = false;
    for (String endpoint in connectedEndpoints.keys) {
      if (endpoint != sourceEndpointId) {
         try {
           int newPyId = await Nearby().sendFilePayload(endpoint, filePath);
           outgoingFilesMap[newPyId] = filename; // track relay progress
           
           String metaData = "META:$newPyId:$nextTtl:$filename";
           await Nearby().sendBytesPayload(endpoint, Uint8List.fromList(metaData.codeUnits));
           forwarded = true;
         } catch(e) { /* ignore */ }
      }
    }
    
    if (forwarded) {
       transferHistory.insert(0, TransferHistoryItem(filename, 0, DateTime.now(), "Mesh Network", TransferStatus.Forwarded));
       notifyListeners();
    }
  }

  // Requirement 2: Multi-Device File Sending 
  Future<void> sendFilesDirect(List<String> targetIds, String filename, String filePath, int ttlSize) async {
    processedFilesHashes.add(filename);
    
    // Save to sent folder Requirement 6
    try {
      String sentDirPath = '/storage/emulated/0/Download/BluetoothSharing/Sent';
      Directory sentDir = Directory(sentDirPath);
      try {
         if (!await sentDir.exists()) await sentDir.create(recursive: true);
      } catch(e) {
         final ext = await getExternalStorageDirectory();
         if (ext != null) {
           sentDirPath = '${ext.path}/BluetoothSharing/Sent';
           sentDir = Directory(sentDirPath);
           if (!await sentDir.exists()) await sentDir.create(recursive: true);
         }
      }
      File(filePath).copy('${sentDir.path}/$filename');
    } catch(e) { /* ignore fallback */ }

    // Broadcast file
    File targetFile = File(filePath);
    int fSize = await targetFile.exists() ? await targetFile.length() : 0;

    for (String id in targetIds) {
      try {
        int pyId = await Nearby().sendFilePayload(id, filePath);
        outgoingFilesMap[pyId] = filename; // track for progress ui
        
        String metaData = "META:$pyId:$ttlSize:$filename";
        await Nearby().sendBytesPayload(id, Uint8List.fromList(metaData.codeUnits));
        
        String targetName = connectedEndpoints[id] ?? "Unknown";
        transferHistory.insert(0, TransferHistoryItem(filename, fSize, DateTime.now(), targetName, TransferStatus.Sent));
      } catch (e) { /* ignore */ }
    }
    notifyListeners();
  }
  
  // Provide formatted file sizes in UI
  String formatBytes(int bytes) {
    if (bytes <= 0) return "Unknown Size";
    const suffixes = ["B", "KB", "MB", "GB", "TB"];
    var i = (bytes == 0) ? 0 : (math.log(bytes) / math.log(1024)).floor();
    return '${(bytes / math.pow(1024, i)).toStringAsFixed(1)} ${suffixes[i]}';
  }
}
