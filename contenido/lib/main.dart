import 'dart:io' show File;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'services/local_idea_meta_store.dart';
import 'services/notification_service.dart';
import 'package:share_plus/share_plus.dart';
import 'theme_controller.dart';
import 'idea_detail_page.dart';
import 'supabase_config.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initSupabase();
  // Initialize local notifications and reschedule any pending ones
  await NotificationService().init();
  // Load persisted theme before runApp
  await ThemeController.instance.init();
  final meta = LocalIdeaMetaStore();
  final schedules = await meta.getAllSchedules();
  final now = DateTime.now();
  for (final entry in schedules.entries) {
    final ideaId = entry.key;
    final when = entry.value;
    if (when.isAfter(now)) {
      final notifId = _notificationIdFromIdeaId(ideaId);
      await NotificationService().scheduleNotification(
        id: notifId,
        scheduledAt: when,
        title: 'Recordatorio de idea',
        body: '¡Es hora de publicar tu idea! 🎯',
      );
    }
  }
  runApp(const MujerCreaApp());
}

int _notificationIdFromIdeaId(String id) => id.hashCode & 0x7fffffff;

class MujerCreaApp extends StatelessWidget {
  const MujerCreaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance.mode,
      builder: (context, mode, _) {
        return MaterialApp(
          title: 'Mujer Crea',
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.pinkAccent.shade100,
              brightness: Brightness.light,
            ),
            useMaterial3: true,
          ),
          darkTheme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.pinkAccent.shade100,
              brightness: Brightness.dark,
            ),
            useMaterial3: true,
          ),
          themeMode: mode,
          home: const AuthPage(),
        );
      },
    );
  }
}

// ============================================================
// 1️⃣ Pantalla de autenticación (Login / Registro)
// ============================================================
class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  bool isLogin = true;
  String message = '';

  Future<void> _authenticate() async {
    final email = emailController.text.trim();
    final password = passwordController.text.trim();
    // Capture navigator before any await to avoid using BuildContext after async gaps
    final navigator = Navigator.of(context);

    try {
      if (isLogin) {
        await supabase.auth.signInWithPassword(
          email: email,
          password: password,
        );
      } else {
        await supabase.auth.signUp(email: email, password: password);
      }
      if (!context.mounted) return;
      navigator.pushReplacement(
        MaterialPageRoute(builder: (_) => const IdeasPage()),
      );
    } catch (e) {
      setState(() {
        message = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.pink.shade50,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Card(
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.favorite, color: Colors.pink.shade300, size: 60),
                  const SizedBox(height: 16),
                  Text(
                    isLogin ? "Bienvenida a Mujer Crea" : "Crea tu cuenta",
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: emailController,
                    decoration: const InputDecoration(labelText: "Correo"),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: passwordController,
                    decoration: const InputDecoration(labelText: "Contraseña"),
                    obscureText: true,
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: _authenticate,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.pinkAccent.shade100,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                      minimumSize: const Size(double.infinity, 48),
                    ),
                    child: Text(isLogin ? "Iniciar sesión" : "Registrarse"),
                  ),
                  TextButton(
                    onPressed: () => setState(() => isLogin = !isLogin),
                    child: Text(isLogin
                        ? "¿No tienes cuenta? Regístrate"
                        : "¿Ya tienes cuenta? Inicia sesión"),
                  ),
                  if (message.isNotEmpty)
                    Text(message,
                        style: const TextStyle(color: Colors.redAccent)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// 2️⃣ Pantalla principal (CRUD de Ideas / Proyectos)
// ============================================================
class IdeasPage extends StatefulWidget {
  const IdeasPage({super.key});

  @override
  State<IdeasPage> createState() => _IdeasPageState();
}

class _IdeasPageState extends State<IdeasPage> {
  final titleController = TextEditingController();
  final descController = TextEditingController();
  final userId = supabase.auth.currentUser?.id;
  List<Map<String, dynamic>> ideas = [];
  final _meta = LocalIdeaMetaStore();
  final _picker = ImagePicker();

  // Image and schedule selections for the new idea form
  String? _pendingImagePath; // persisted file path (mobile/desktop)
  XFile? _pickedXFile; // used on web only for preview
  DateTime? _selectedDate; // date selection
  TimeOfDay? _selectedTime; // time selection

  // Cached meta for rendering list
  Map<String, String> _imagePaths = {};
  Map<String, DateTime> _schedules = {};

  @override
  void initState() {
    super.initState();
    _loadIdeas();
  }

  Future<void> _loadIdeas() async {
    final response = await supabase
        .from('ideas')
        .select()
        .eq('user_id', userId!)
        .order('created_at', ascending: false);
    final items = List<Map<String, dynamic>>.from(response);
    // Fetch local meta for all ideas
    final allImagePaths = await _meta.getAllImagePaths();
    final allSchedules = await _meta.getAllSchedules();
    setState(() {
      ideas = items;
      _imagePaths = allImagePaths;
      _schedules = allSchedules;
    });
  }

  Future<void> _addIdea() async {
    // Insert and return id
    final inserted = await supabase
        .from('ideas')
        .insert({
          'user_id': userId,
          'title': titleController.text,
          'description': descController.text,
        })
        .select('id')
        .single();

    final String? ideaId = inserted['id'] as String?;

    // Save image meta if present
    if (ideaId != null && _pendingImagePath != null) {
      await _meta.setImagePath(ideaId, _pendingImagePath!);
    }

    // Schedule notification if date+time selected and time is in the future
    if (ideaId != null && _selectedDate != null && _selectedTime != null) {
      final when = DateTime(
        _selectedDate!.year,
        _selectedDate!.month,
        _selectedDate!.day,
        _selectedTime!.hour,
        _selectedTime!.minute,
      );
      if (when.isAfter(DateTime.now())) {
        await _meta.setSchedule(ideaId, when);
        final notifId = _notificationIdFromIdeaId(ideaId);
        await NotificationService().scheduleNotification(
          id: notifId,
          scheduledAt: when,
          title: 'Idea: ${titleController.text}',
          body: '¡Es el momento de publicarla! 📣',
        );
      }
    }

    titleController.clear();
    descController.clear();
    _pendingImagePath = null;
    _pickedXFile = null;
    _selectedDate = null;
    _selectedTime = null;
    _loadIdeas();
  }

  Future<void> _deleteIdea(String id) async {
    await supabase.from('ideas').delete().eq('id', id);
    // Clean up local meta and cancel notification
    final path = _imagePaths[id];
    if (path != null && !kIsWeb) {
      await _meta.deleteFileIfExists(path);
    }
    await _meta.removeImagePath(id);
    await _meta.removeSchedule(id);
    await NotificationService().cancel(_notificationIdFromIdeaId(id));
    _loadIdeas();
  }

  Future<void> _pickFromGallery() async {
    final x = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (x == null) return;
    if (kIsWeb) {
      setState(() {
        _pickedXFile = x;
        _pendingImagePath = null;
      });
    } else {
      final persisted = await LocalIdeaMetaStore().persistToAppDir(File(x.path));
      setState(() {
        _pendingImagePath = persisted;
        _pickedXFile = null;
      });
    }
  }

  Future<void> _takePhoto() async {
    final x = await _picker.pickImage(source: ImageSource.camera, imageQuality: 85);
    if (x == null) return;
    if (kIsWeb) {
      setState(() {
        _pickedXFile = x;
        _pendingImagePath = null;
      });
    } else {
      final persisted = await LocalIdeaMetaStore().persistToAppDir(File(x.path));
      setState(() {
        _pendingImagePath = persisted;
        _pickedXFile = null;
      });
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (picked != null) {
      setState(() => _selectedTime = picked);
    }
  }

  String _formatSchedule(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.day)}/${two(dt.month)}/${dt.year} ${two(dt.hour)}:${two(dt.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.pink.shade50,
      appBar: AppBar(
        title: const Text("Mis Ideas 💡"),
        backgroundColor: Colors.pinkAccent.shade100,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Tema claro/oscuro',
            icon: const Icon(Icons.brightness_6),
            onPressed: () => ThemeController.instance.toggle(),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              // Capture navigator before any await
              final navigator = Navigator.of(context);
              await supabase.auth.signOut();
              if (!context.mounted) return;
              navigator.pushReplacement(
                MaterialPageRoute(builder: (_) => const AuthPage()),
              );
            },
          )
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: titleController,
              decoration: const InputDecoration(
                labelText: "Título de la idea",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: descController,
              decoration: const InputDecoration(
                labelText: "Descripción",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.photo),
                    label: const Text('Galería'),
                    onPressed: _pickFromGallery,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Tomar foto'),
                    onPressed: _takePhoto,
                  ),
                ),
              ],
            ),
            if (_pendingImagePath != null || _pickedXFile != null)
              Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle, color: Colors.green),
                    const SizedBox(width: 6),
                    const Text('Imagen lista para guardar'),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.date_range),
                    label: Text(_selectedDate == null
                        ? 'Elegir fecha'
                        : _formatSchedule(DateTime(
                            _selectedDate!.year,
                            _selectedDate!.month,
                            _selectedDate!.day,
                            _selectedTime?.hour ?? 0,
                            _selectedTime?.minute ?? 0,
                          ))),
                    onPressed: _pickDate,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.access_time),
                    label: Text(
                        _selectedTime == null ? 'Elegir hora' : _selectedTime!.format(context)),
                    onPressed: _pickTime,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text("Agregar Idea"),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.pinkAccent.shade100,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 48),
              ),
              onPressed: _addIdea,
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ideas.isEmpty
                  ? const Center(
                      child: Text("Aún no tienes ideas registradas 💭"),
                    )
                  : ListView.builder(
                      itemCount: ideas.length,
                      itemBuilder: (context, index) {
                        final idea = ideas[index];
                        final ideaId = idea['id'] as String?;
                        final imgPath = ideaId != null ? _imagePaths[ideaId] : null;
                        final schedule = ideaId != null ? _schedules[ideaId] : null;
                        return Card(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: ListTile(
                            onTap: () {
                              final id = ideaId;
                              if (id != null) {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => IdeaDetailPage(ideaId: id),
                                  ),
                                );
                              }
                            },
                            leading: imgPath != null && !kIsWeb
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.file(
                                      File(imgPath),
                                      width: 56,
                                      height: 56,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                : const Icon(Icons.lightbulb, color: Colors.amber),
                            title: Text(idea['title'] ?? ''),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if ((idea['description'] ?? '').toString().isNotEmpty)
                                  Text(idea['description'] ?? ''),
                                if (schedule != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4.0),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.alarm, size: 16),
                                        const SizedBox(width: 4),
                                        Text(_formatSchedule(schedule)),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                            trailing: PopupMenuButton<String>(
                              onSelected: (v) {
                                if (v == 'edit') {
                                  _openEditIdeaSheet(idea);
                                } else if (v == 'share') {
                                  _shareIdea(idea);
                                } else if (v == 'delete') {
                                  _deleteIdea(idea['id']);
                                }
                              },
                              itemBuilder: (context) => [
                                const PopupMenuItem(value: 'edit', child: Text('Editar')),
                                const PopupMenuItem(value: 'share', child: Text('Compartir')),
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Eliminar', style: TextStyle(color: Colors.red)),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSnack(String msg) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _shareIdea(Map<String, dynamic> idea) async {
    final title = (idea['title'] ?? '').toString();
    final desc = (idea['description'] ?? '').toString();
    final text = title.isNotEmpty ? '$title\n\n$desc' : desc;
    if (text.trim().isEmpty) return;
    // ignore: deprecated_member_use
    await Share.share(text);
  }

  Future<void> _openEditIdeaSheet(Map<String, dynamic> idea) async {
    final ideaId = (idea['id'] as String?) ?? '';
    final title = (idea['title'] ?? '').toString();
    final desc = (idea['description'] ?? '').toString();
    final currentPath = _imagePaths[ideaId];
    final currentSchedule = _schedules[ideaId];

    final titleCtl = TextEditingController(text: title);
    final descCtl = TextEditingController(text: desc);
    String? newImagePath = currentPath;
    DateTime? newDate = currentSchedule;
    TimeOfDay? newTime = currentSchedule != null
        ? TimeOfDay(hour: currentSchedule.hour, minute: currentSchedule.minute)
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
                // Web: no persist path, skip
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
                        Flexible(child: Text('Imagen actualizada')),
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
                          // Update Supabase
                          await supabase
                              .from('ideas')
                              .update({
                                'title': titleCtl.text,
                                'description': descCtl.text,
                              })
                              .eq('id', ideaId);

                          // Update image meta
                          if (newImagePath != null) {
                            await _meta.setImagePath(ideaId, newImagePath!);
                          }

                          // Reschedule notification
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
                          await _loadIdeas();
                          _showSnack('Idea actualizada');
                        },
                        child: const Text('Guardar'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          // Remove schedule
                          await _meta.removeSchedule(ideaId);
                          await NotificationService().cancel(
                              _notificationIdFromIdeaId(ideaId));
                          if (context.mounted) Navigator.pop(context);
                          await _loadIdeas();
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
}
