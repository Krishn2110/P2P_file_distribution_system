import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:nearby_connections/nearby_connections.dart';
import '../controllers/mesh_network_controller.dart';
import 'history_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Set<String> selectedEndpoints = {};
  int ttlValue = 3;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<MeshNetworkController>().initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: colorScheme.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 24,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(Icons.wifi_tethering, color: colorScheme.primary, size: 20),
            ),
            const SizedBox(width: 12),
            Text(
              'MeshShare',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: colorScheme.onSurface,
                letterSpacing: -0.5,
                fontSize: 20,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.history_rounded, color: colorScheme.onSurface.withValues(alpha: 0.7)),
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoryScreen()));
            },
          ),
          const SizedBox(width: 16),
        ],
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
          // Merge discovered and connected
          List<String> allDevices = [
             ...controller.connectedEndpoints.keys,
             ...controller.discoveredEndpoints.keys.where((k) => !controller.connectedEndpoints.containsKey(k))
          ];

          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                           Text(
                            'Network Devices',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: colorScheme.onSurface,
                                ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              color: colorScheme.secondary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(16)
                            ),
                            child: Text(
                              '${controller.connectedEndpoints.length} Connected',
                              style: TextStyle(color: colorScheme.secondary, fontWeight: FontWeight.bold, fontSize: 12),
                            ),
                          )
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Select devices to send a file or broadcast to all automatically.',
                        style: TextStyle(color: colorScheme.onSurface.withValues(alpha: 0.6)),
                      ),
                    ],
                  ),
                ),
              ),

              if (allDevices.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(strokeWidth: 2, color: colorScheme.primary.withValues(alpha: 0.5)),
                        const SizedBox(height: 16),
                        Text('Scanning for nearby devices...', style: TextStyle(color: colorScheme.onSurface.withValues(alpha: 0.5))),
                      ],
                    ),
                  ),
                )
              else
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      String id = allDevices[index];
                      bool isConnected = controller.connectedEndpoints.containsKey(id);
                      String dName = isConnected ? controller.connectedEndpoints[id]! : controller.discoveredEndpoints[id]!;
                      bool isSelected = selectedEndpoints.contains(id);

                      return GestureDetector(
                        onTap: () {
                          if (!isConnected) return;
                          setState(() {
                            if (isSelected) selectedEndpoints.remove(id);
                            else selectedEndpoints.add(id);
                          });
                        },
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isSelected ? colorScheme.primary.withValues(alpha: 0.05) : colorScheme.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSelected ? colorScheme.primary.withValues(alpha: 0.3) : colorScheme.onSurface.withValues(alpha: 0.05)
                            ),
                            boxShadow: isSelected ? [] : [
                              BoxShadow(
                                color: colorScheme.onSurface.withValues(alpha: 0.02),
                                blurRadius: 10, offset: const Offset(0, 4)
                              )
                            ]
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: isConnected ? colorScheme.secondary.withValues(alpha: 0.1) : Colors.grey.withValues(alpha: 0.1),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(Icons.smartphone, color: isConnected ? colorScheme.secondary : Colors.grey),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(dName, style: TextStyle(fontWeight: FontWeight.bold, color: colorScheme.onSurface)),
                                    Text(
                                      id, // Displaying pseudo-MAC/ID as requested
                                      style: TextStyle(fontSize: 12, color: colorScheme.onSurface.withValues(alpha: 0.4), fontFamily: 'monospace'),
                                    )
                                  ],
                                ),
                              ),
                              if (isConnected) 
                                Checkbox(
                                  value: isSelected,
                                  activeColor: colorScheme.primary,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                                  onChanged: (val) {
                                    setState(() {
                                      if (val == true) selectedEndpoints.add(id);
                                      else selectedEndpoints.remove(id);
                                    });
                                  },
                                )
                              else
                                Text('Connecting...', style: TextStyle(fontSize: 12, color: Colors.grey, fontStyle: FontStyle.italic))
                            ],
                          ),
                        ),
                      );
                    },
                    childCount: allDevices.length,
                  ),
                ),
                
              if (controller.payloadUpdates.values.any((u) => u.status == PayloadStatus.IN_PROGRESS))
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Active Transfers', style: TextStyle(fontWeight: FontWeight.bold, color: colorScheme.onSurface, fontSize: 16)),
                        const SizedBox(height: 12),
                        ...controller.payloadUpdates.values.where((u) => u.status == PayloadStatus.IN_PROGRESS).map((update) {
                          String fName = controller.outgoingFilesMap[update.id] ?? "Receiving File...";
                          double progress = update.totalBytes == 0 ? 0 : update.bytesTransferred / update.totalBytes;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: colorScheme.primary.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: colorScheme.primary.withValues(alpha: 0.2)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(child: Text(fName, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: colorScheme.onSurface))),
                                    Text('${(progress * 100).toStringAsFixed(1)}%', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: colorScheme.primary)),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                LinearProgressIndicator(
                                  value: progress,
                                  backgroundColor: colorScheme.onSurface.withValues(alpha: 0.1),
                                  color: colorScheme.primary,
                                  borderRadius: BorderRadius.circular(4),
                                )
                              ],
                            ),
                          );
                        })
                      ],
                    ),
                  )
                ),

              const SliverToBoxAdapter(child: SizedBox(height: 100)) // padding for bottom bar
            ],
          );
        },
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: Consumer<MeshNetworkController>(
        builder: (context, controller, child) {
           bool hasConnections = controller.connectedEndpoints.isNotEmpty;
           return AnimatedOpacity(
             opacity: hasConnections ? 1.0 : 0.0,
             duration: const Duration(milliseconds: 300),
             child: Container(
               margin: const EdgeInsets.symmetric(horizontal: 24),
               height: 60,
               width: double.infinity,
               child: ElevatedButton(
                 style: ElevatedButton.styleFrom(
                   backgroundColor: colorScheme.primary,
                   foregroundColor: Colors.white,
                   shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                   elevation: 10,
                   shadowColor: colorScheme.primary.withValues(alpha: 0.5),
                 ),
                 onPressed: !hasConnections ? null : () => _showSendOptions(context, controller),
                 child: Row(
                   mainAxisAlignment: MainAxisAlignment.center,
                   children: [
                     const Icon(Icons.send_rounded),
                     const SizedBox(width: 12),
                     Text(
                       selectedEndpoints.isEmpty ? 'Send to All' : 'Send to Selected (${selectedEndpoints.length})',
                       style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                     )
                   ],
                 ),
               ),
             ),
           );
        }
      ),
    );
  }

  void _showSendOptions(BuildContext context, MeshNetworkController controller) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            return Container(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Sending Options', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Mesh TTL (Hops):', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                      Row(
                        children: [
                           IconButton(
                             icon: const Icon(Icons.remove_circle_outline),
                             onPressed: () { if (ttlValue > 1) setModalState(() => ttlValue--); }
                           ),
                           Text('$ttlValue', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                           IconButton(
                             icon: const Icon(Icons.add_circle_outline),
                             onPressed: () { if (ttlValue < 10) setModalState(() => ttlValue++); }
                           ),
                        ],
                      )
                    ],
                  ),
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                       style: ElevatedButton.styleFrom(
                         backgroundColor: Theme.of(context).colorScheme.primary,
                         foregroundColor: Colors.white,
                         shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                       ),
                       onPressed: () async {
                          Navigator.pop(ctx);
                          FilePickerResult? result = await FilePicker.platform.pickFiles();
                          if (result != null && result.files.single.path != null) {
                            String path = result.files.single.path!;
                            String name = result.files.single.name;
                            
                            List<String> targets = selectedEndpoints.isEmpty 
                                ? controller.connectedEndpoints.keys.toList() 
                                : selectedEndpoints.toList();
                                
                            await controller.sendFilesDirect(targets, name, path, ttlValue);
                            
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                 SnackBar(
                                   content: Text('Sending $name to ${targets.length} device(s)'),
                                   backgroundColor: Theme.of(context).colorScheme.secondary,
                                 ),
                              );
                            }
                          }
                       },
                       child: const Text('Pick File & Send', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                  )
                ],
              ),
            );
          }
        );
      }
    );
  }
}
