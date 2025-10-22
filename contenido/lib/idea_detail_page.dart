import 'dart:io' show File;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'services/local_idea_meta_store.dart';
import 'services/notification_service.dart';
import 'supabase_config.dart';

class IdeaDetailPage extends StatefulWidget {
  final String ideaId;
  const IdeaDetailPage({super.key, required this.ideaId});

  @override
  State<IdeaDetailPage> createState() => _IdeaDetailPageState();
}

class _IdeaDetailPageState extends State<IdeaDetailPage> {
  Map<String, dynamic>? _idea;
  String? _imagePath;
  DateTime? _schedule;

  final _meta = LocalIdeaMetaStore();
  final _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final idea = await supabase.from('ideas').select().eq('id', widget.ideaId).single();
    final img = await _meta.getImagePath(widget.ideaId);
    final sch = await _meta.getSchedule(widget.ideaId);
    setState(() {
      _idea = Map<String, dynamic>.from(idea);
      _imagePath = img;
      _schedule = sch;
    });
  }

  String _formatSchedule(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.day)}/${two(dt.month)}/${dt.year} ${two(dt.hour)}:${two(dt.minute)}';
  }

  void _showSnack(String msg) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _share() async {
    final title = (_idea?['title'] ?? '').toString();
    final desc = (_idea?['description'] ?? '').toString();
    final text = title.isNotEmpty ? '$title\n\n$desc' : desc;
    if (text.trim().isEmpty) return;
    // ignore: deprecated_member_use
    await Share.share(text);
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar idea'),
        content: const Text('¿Estás segura de eliminar esta idea?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Eliminar')),
        ],
      ),
    );
    if (ok == true) {
      await supabase.from('ideas').delete().eq('id', widget.ideaId);
      if (_imagePath != null && !kIsWeb) {
        await _meta.deleteFileIfExists(_imagePath!);
      }
      await _meta.removeImagePath(widget.ideaId);
      await _meta.removeSchedule(widget.ideaId);
      await NotificationService().cancel(_notificationIdFromIdeaId(widget.ideaId));
      if (!mounted) return;
      Navigator.pop(context);
      _showSnack('Idea eliminada');
    }
  }

  Future<void> _openEditSheet() async {
    if (_idea == null) return;
    final ideaId = widget.ideaId;
    final titleCtl = TextEditingController(text: (_idea!['title'] ?? '').toString());
    final descCtl = TextEditingController(text: (_idea!['description'] ?? '').toString());
    String? newImagePath = _imagePath;
    DateTime? newDate = _schedule;
    TimeOfDay? newTime = _schedule != null
        ? TimeOfDay(hour: _schedule!.hour, minute: _schedule!.minute)
        : null;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + 16,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: StatefulBuilder(builder: (context, setModalState) {
            Future<void> pickGallery() async {
              final x = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
              if (x == null) return;
              if (kIsWeb) {
                setModalState(() {});
              } else {
                final persisted = await _meta.persistToAppDir(File(x.path));
                setModalState(() => newImagePath = persisted);
              }
            }

            Future<void> takePhoto() async {
              final x = await _picker.pickImage(source: ImageSource.camera, imageQuality: 85);
              if (x == null) return;
              if (kIsWeb) {
                setModalState(() {});
              } else {
                final persisted = await _meta.persistToAppDir(File(x.path));
                setModalState(() => newImagePath = persisted);
              }
            }

            Future<void> pickDate() async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: context,
                initialDate: newDate ?? now,
                firstDate: now,
                lastDate: DateTime(now.year + 5),
              );
              if (picked != null) setModalState(() => newDate = picked);
            }

            Future<void> pickTime() async {
              final picked = await showTimePicker(
                context: context,
                initialTime: newTime ?? TimeOfDay.now(),
              );
              if (picked != null) setModalState(() => newTime = picked);
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Editar idea', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                TextField(
                  controller: titleCtl,
                  decoration: const InputDecoration(labelText: 'Título'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: descCtl,
                  decoration: const InputDecoration(labelText: 'Descripción'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.photo),
                        label: const Text('Galería'),
                        onPressed: pickGallery,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.camera_alt),
                        label: const Text('Tomar foto'),
                        onPressed: takePhoto,
                      ),
                    ),
                  ],
                ),
                if (newImagePath != null && !kIsWeb)
                  Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle, color: Colors.green),
                        const SizedBox(width: 6),
                        const Text('Imagen lista'),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.date_range),
                        label: Text(newDate == null
                            ? 'Elegir fecha'
                            : _formatSchedule(DateTime(
                                newDate!.year,
                                newDate!.month,
                                newDate!.day,
                                newTime?.hour ?? 0,
                                newTime?.minute ?? 0,
                              ))),
                        onPressed: pickDate,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.access_time),
                        label: Text(newTime == null
                            ? 'Elegir hora'
                            : newTime!.format(context)),
                        onPressed: pickTime,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: () async {
                          await supabase
                              .from('ideas')
                              .update({
                                'title': titleCtl.text,
                                'description': descCtl.text,
                              })
                              .eq('id', ideaId);
                          if (newImagePath != null) {
                            await _meta.setImagePath(ideaId, newImagePath!);
                          }
                          if (newDate != null && newTime != null) {
                            final when = DateTime(
                              newDate!.year,
                              newDate!.month,
                              newDate!.day,
                              newTime!.hour,
                              newTime!.minute,
                            );
                            await _meta.setSchedule(ideaId, when);
                            final notifId = _notificationIdFromIdeaId(ideaId);
                            await NotificationService().cancel(notifId);
                            if (when.isAfter(DateTime.now())) {
                              await NotificationService().scheduleNotification(
                                id: notifId,
                                scheduledAt: when,
                                title: 'Idea: ${titleCtl.text}',
                                body: '¡Es el momento de publicarla! 📣',
                              );
                            }
                          }
                          if (context.mounted) Navigator.pop(context);
                          await _load();
                          _showSnack('Idea actualizada');
                        },
                        child: const Text('Guardar'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          await _meta.removeSchedule(ideaId);
                          await NotificationService().cancel(
                              _notificationIdFromIdeaId(ideaId));
                          if (context.mounted) Navigator.pop(context);
                          await _load();
                          _showSnack('Recordatorio eliminado');
                        },
                        child: const Text('Quitar recordatorio'),
                      ),
                    ),
                  ],
                ),
              ],
            );
          }),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final idea = _idea;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalle de Idea'),
        actions: [
          IconButton(onPressed: _share, icon: const Icon(Icons.share)),
          IconButton(onPressed: _confirmDelete, icon: const Icon(Icons.delete_outline)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openEditSheet,
        icon: const Icon(Icons.edit),
        label: const Text('Editar'),
      ),
      body: idea == null
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_imagePath != null && !kIsWeb)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(
                        File(_imagePath!),
                        width: double.infinity,
                        height: 220,
                        fit: BoxFit.cover,
                      ),
                    )
                  else
                    Container(
                      width: double.infinity,
                      height: 180,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(Icons.image, size: 48),
                    ),
                  const SizedBox(height: 16),
                  Text(
                    (idea['title'] ?? '').toString(),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text((idea['description'] ?? '').toString()),
                  const SizedBox(height: 12),
                  if (_schedule != null)
                    Row(
                      children: [
                        const Icon(Icons.alarm),
                        const SizedBox(width: 6),
                        Text(_formatSchedule(_schedule!)),
                      ],
                    )
                ],
              ),
            ),
    );
  }
}

int _notificationIdFromIdeaId(String id) => id.hashCode & 0x7fffffff;
