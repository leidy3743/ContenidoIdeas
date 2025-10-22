import 'package:supabase_flutter/supabase_flutter.dart';

// 🔑 Reemplaza con tus datos de Supabase
const supabaseUrl = 'https://qpardzqqstjbwtzzbdmz.supabase.co';
const supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InFwYXJkenFxc3RqYnd0enpiZG16Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjA0NjcxMDYsImV4cCI6MjA3NjA0MzEwNn0.yBrZGDBfQGe0HbVVMn1LYgPLglwch73jELo4N_Y4x0I';

// Instancia global de Supabase
final supabase = Supabase.instance.client;

// Inicializador (se llama en main)
Future<void> initSupabase() async {
  await Supabase.initialize(
    url: supabaseUrl,
    anonKey: supabaseAnonKey,
  );
}
