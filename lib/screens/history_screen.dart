import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../controllers/mesh_network_controller.dart';
import 'package:intl/intl.dart'; 

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: colorScheme.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 0,
        title: Text(
          'Transfer History',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: colorScheme.onSurface,
            letterSpacing: -0.5,
          ),
        ),
        iconTheme: IconThemeData(color: colorScheme.onSurface),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.0),
          child: Container(
            color: colorScheme.onSurface.withValues(alpha: 0.05),
            height: 1.0,
          ),
        ),
      ),
      body: Consumer<MeshNetworkController>(
        builder: (context, controller, child) {
          if (controller.transferHistory.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.history_toggle_off_rounded, size: 64, color: colorScheme.onSurface.withValues(alpha: 0.2)),
                  const SizedBox(height: 16),
                  Text('No transfers recorded yet.', style: TextStyle(color: colorScheme.onSurface.withValues(alpha: 0.5))),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            itemCount: controller.transferHistory.length,
            itemBuilder: (context, index) {
              final item = controller.transferHistory[index];
              return _buildHistoryCard(context, item, controller);
            },
          );
        },
      ),
    );
  }

  Widget _buildHistoryCard(BuildContext context, TransferHistoryItem item, MeshNetworkController controller) {
    final colorScheme = Theme.of(context).colorScheme;
    
    // Determine iconography and coloring based on status
    IconData statusIcon;
    Color statusColor;
    switch (item.status) {
       case TransferStatus.Sent:
          statusIcon = Icons.upload_rounded;
          statusColor = colorScheme.primary; 
          break;
       case TransferStatus.Received:
          statusIcon = Icons.download_rounded;
          statusColor = colorScheme.secondary; 
          break;
       case TransferStatus.Forwarded:
          statusIcon = Icons.wifi_tethering_rounded;
          statusColor = Colors.orange;
          break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.onSurface.withValues(alpha: 0.05)),
        boxShadow: [
          BoxShadow(
            color: colorScheme.onSurface.withValues(alpha: 0.02),
            blurRadius: 10, offset: const Offset(0, 4)
          )
        ]
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(statusIcon, color: statusColor, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.filename,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: colorScheme.onSurface),
                  maxLines: 1, 
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      item.status.name.toUpperCase(),
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "• ${controller.formatBytes(item.sizeBytes)} • ${DateFormat('HH:mm:ss').format(item.timestamp)}",
                        style: TextStyle(fontSize: 12, color: colorScheme.onSurface.withValues(alpha: 0.5)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  item.status == TransferStatus.Sent ? "To: ${item.deviceName}" : "From: ${item.deviceName}",
                  style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: colorScheme.onSurface.withValues(alpha: 0.6)),
                )
              ],
            ),
          )
        ],
      ),
    );
  }
}
