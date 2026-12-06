import 'package:flutter/material.dart';
import 'package:plantai/widgets/logotipo.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:plantai/widgets/ventanas_info.dart';
import 'package:plantai/design_system.dart';
import 'package:plantai/screens/history_screen.dart';
import 'package:plantai/services/auth_service.dart';
import 'package:plantai/services/notificaciones_service.dart';
import 'package:plantai/services/storage_service.dart';
import 'package:plantai/services/tema.dart';
import 'package:plantai/screens/registro_screen.dart';
import 'package:image_picker/image_picker.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _auth = FirebaseAuth.instance;
  User? _currentUser;

  bool _notifications = true;
  bool _subiendoFoto = false;

  @override
  void initState() {
    super.initState();
    _currentUser = _auth.currentUser;
    _cargarPreferencias();
  }

  Future<void> _cargarPreferencias() async {
    final activas = await NotificacionesService.activas;
    if (mounted) setState(() => _notifications = activas);
  }

  Future<void> _cambiarNotificaciones(bool valor) async {
    setState(() => _notifications = valor);
    final ok = await NotificacionesService.cambiar(valor);
    if (!mounted) return;
    if (!ok) {
      setState(() => _notifications = false);
      _aviso('Para recibir avisos, permite las notificaciones de PlantAI en los ajustes del celular');
    } else {
      _aviso(valor ? 'Notificaciones del clima activadas' : 'Notificaciones desactivadas');
    }
  }

  String? get _fotoPerfil {
    final url = _currentUser?.photoURL?.trim() ?? '';
    return url.isEmpty ? null : url;
  }

  Future<void> _cambiarFoto() async {
    if (_subiendoFoto) return;
    final user = _auth.currentUser;
    if (user == null) return;

    final opcion = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Foto de perfil', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_rounded, color: AppColors.deepGreen),
            title: const Text('Tomar una foto', style: TextStyle(fontSize: 16)),
            onTap: () => Navigator.pop(ctx, 'camara'),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined, color: AppColors.deepGreen),
            title: const Text('Elegir de la galería', style: TextStyle(fontSize: 16)),
            onTap: () => Navigator.pop(ctx, 'galeria'),
          ),
          if (_fotoPerfil != null)
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Color(0xFFA43010)),
              title: const Text('Quitar la foto', style: TextStyle(fontSize: 16, color: Color(0xFFA43010))),
              onTap: () => Navigator.pop(ctx, 'quitar'),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (opcion == null || !mounted) return;

    if (opcion == 'quitar') {
      await _guardarFoto(user, null);
      return;
    }

    XFile? elegida;
    try {
      elegida = await ImagePicker().pickImage(
        source: opcion == 'camara' ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 600,
        maxHeight: 600,
        imageQuality: 85,
        preferredCameraDevice: CameraDevice.front,
      );
    } catch (e) {
      debugPrint('PERFIL: no se pudo abrir la cámara o la galería -> $e');
      _aviso('No se pudo abrir la cámara o la galería');
      return;
    }
    if (elegida == null || !mounted) return;

    setState(() => _subiendoFoto = true);
    try {
      final url = await StorageService()
          .uploadProfilePhoto(elegida, user.uid)
          .timeout(const Duration(seconds: 30));
      await _guardarFoto(user, url);
    } catch (e) {
      debugPrint('PERFIL: no se pudo subir la foto -> $e');
      _aviso('No se pudo subir la foto. Revisa tu conexión e inténtalo de nuevo');
    } finally {
      if (mounted) setState(() => _subiendoFoto = false);
    }
  }

  Future<void> _guardarFoto(User user, String? url) async {
    try {
      await user.updatePhotoURL(url);
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set({'photoURL': url ?? ''}, SetOptions(merge: true))
            .timeout(const Duration(seconds: 8));
      } catch (e) {
        debugPrint('PERFIL: no se pudo guardar la foto en Firestore -> $e');
      }
      await user.reload();
      if (!mounted) return;
      setState(() => _currentUser = _auth.currentUser);
      _aviso(url == null ? 'Foto de perfil quitada' : 'Foto de perfil actualizada');
    } catch (e) {
      debugPrint('PERFIL: no se pudo actualizar la foto -> $e');
      _aviso('No se pudo actualizar la foto. Inténtalo de nuevo');
    }
  }

  Future<void> _signOut() => cerrarSesion(context);

  void _aviso(String texto) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _editarPerfil() async {
    final user = _auth.currentUser;
    if (user == null) return;
    final ctrl = TextEditingController(text: user.displayName ?? '');
    final foto = _fotoPerfil;
    const cambiarFoto = '\u0000foto';
    final nuevo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Editar perfil'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            FotoOriginal(
              child: CircleAvatar(
                radius: 44,
                backgroundColor: const Color(0xFFE8F5E9),
                foregroundImage: foto != null ? NetworkImage(foto) : null,
                child: const Icon(Icons.person, size: 48, color: Colors.grey),
              ),
            ),
            TextButton.icon(
              onPressed: () => Navigator.pop(ctx, cambiarFoto),
              style: TextButton.styleFrom(foregroundColor: AppColors.deepGreen, minimumSize: const Size(48, 48)),
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(foto == null ? 'Poner una foto' : 'Cambiar la foto',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: ctrl,
              textCapitalization: TextCapitalization.words,
              maxLength: 40,
              style: const TextStyle(fontSize: 17),
              decoration: const InputDecoration(labelText: 'Tu nombre', border: OutlineInputBorder()),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.deepGreen),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (nuevo == cambiarFoto) {
      await _cambiarFoto();
      return;
    }
    if (nuevo == (user.displayName ?? '').trim()) return;
    if (nuevo == null || nuevo.isEmpty) return;
    try {
      await user.updateDisplayName(nuevo);
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set({'displayName': nuevo}, SetOptions(merge: true))
          .timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('PERFIL: no se pudo guardar en Firestore -> $e');
    }
    await user.reload();
    if (!mounted) return;
    setState(() => _currentUser = _auth.currentUser);
    _aviso('Nombre actualizado');
  }

  Future<void> _cambiarContrasena() async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null) return;
    final usaClave = user.providerData.any((p) => p.providerId == 'password');
    if (!usaClave) {
      await mostrarInfo(context,
          icono: Icons.lock_outline,
          titulo: 'Cambiar contraseña',
          texto: 'Entraste con tu cuenta de Google, así que no tienes una contraseña de PlantAI.\n\n'
              'Para cambiar la contraseña de Google, hazlo desde la configuración de tu cuenta de Google.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.lock_reset, color: AppColors.deepGreen, size: 36),
        title: const Text('Cambiar contraseña'),
        content: Text('Te enviaremos un enlace a:\n$email\n\nÁbrelo y escribe tu nueva contraseña. '
            'Si no lo ves, revisa la carpeta Spam.', style: const TextStyle(fontSize: 15, height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.deepGreen),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Enviar enlace'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await EmailAuthService().resetPassword(email);
      _aviso('Enlace enviado a $email');
    } on FirebaseAuthException catch (e) {
      _aviso(EmailAuthService.message(e));
    } catch (_) {
      _aviso('No se pudo enviar. Inténtalo de nuevo');
    }
  }

  void _seguridad() {
    final u = _auth.currentUser;
    final metodo = (u?.providerData.any((p) => p.providerId == 'google.com') ?? false)
        ? 'Cuenta de Google'
        : 'Correo y contraseña';
    mostrarInfo(context,
        icono: Icons.security_outlined,
        titulo: 'Seguridad',
        texto: 'Correo: ${u?.email ?? '-'}\n'
            'Forma de ingreso: $metodo\n'
            'Correo verificado: ${(u?.emailVerified ?? false) ? 'Sí' : 'No'}\n\n'
            'Consejos:\n• No compartas tu contraseña.\n'
            '• Si usas un celular prestado, cierra sesión al terminar.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F8E9),
      appBar: _buildAppBar(),
      body: SingleChildScrollView(
        child: Column(
          children: [
            _buildProfileHeader(),
            const SizedBox(height: 24),
            _buildSection('CUENTA', [
              _buildSettingTile(Icons.lock_outline, 'Cambiar contraseña', onTap: _cambiarContrasena),
              _buildSettingTile(Icons.security_outlined, 'Seguridad', onTap: _seguridad),
            ]),
            _buildSection('PREFERENCIAS', [
              _buildSwitchTile(Icons.notifications_none_rounded, 'Notificaciones', _notifications, _cambiarNotificaciones,
                  subtitle: 'Clima de cada mañana y alertas de riesgo'),
              ValueListenableBuilder<bool>(
                valueListenable: Tema.letraGrande,
                builder: (_, grande, _) => _buildSwitchTile(
                    Icons.format_size_rounded, 'Letra grande', grande, (val) => Tema.cambiarLetra(val),
                    subtitle: 'Textos más grandes, fáciles de leer al sol'),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: Tema.oscuro,
                builder: (_, oscuro, _) => _buildSwitchTile(
                    Icons.dark_mode_outlined, 'Modo oscuro', oscuro, (val) => Tema.cambiar(val),
                    subtitle: oscuro ? 'Fondo oscuro activado' : 'Fondo claro activado'),
              ),
            ]),
            _buildSection('AYUDA', [
              _buildSettingTile(Icons.help_outline_rounded, 'Cómo usar PlantAI', onTap: () => mostrarInfo(context,
                  icono: Icons.help_outline_rounded,
                  titulo: 'Cómo usar PlantAI',
                  texto: '1. En Inicio toca «Tomar una foto». Acércate a la hoja que tiene la mancha, a un palmo, con buena luz.\n'
                      '2. También puedes elegir una foto guardada.\n'
                      '3. PlantAI te dirá si la hoja está sana o tiene tizón temprano (alternaria) o tizón tardío (rancha).\n'
                      '4. Responde las preguntas y verás los productos que te sirven y cómo aplicarlos.\n'
                      '5. Con «Buscar producto» sabes si un producto está registrado, su dosis y su carencia.\n'
                      '6. En «Historial» encuentras tus análisis anteriores.\n\n'
                      'Antes de aplicar un producto, lee siempre su etiqueta y consulta a un técnico agrónomo.')),
              _buildSettingTile(Icons.info_outline_rounded, 'Acerca de PlantAI', onTap: () => mostrarInfo(context,
                  icono: Icons.info_outline_rounded,
                  titulo: 'Acerca de PlantAI',
                  texto: 'PlantAI ayuda a los productores de papa a detectar a tiempo el tizón temprano y el tizón tardío '
                      'con una foto de la hoja, y recomienda tratamientos registrados en SENASA.\n\n'
                      'El análisis de la foto, los productos y el cuidado del suelo funcionan sin internet.\n\nVersión 1.0')),
              _buildSettingTile(Icons.verified_user_outlined, 'Privacidad', onTap: () => mostrarInfo(context,
                  icono: Icons.verified_user_outlined,
                  titulo: 'Privacidad',
                  texto: 'PlantAI guarda tu nombre, tu correo y las fotos que analizas para mostrarte tu historial.\n\n'
                      'La ubicación se usa solo para mostrar el clima de tu zona y no se comparte.\n\n'
                      'El registro de actividad se guarda solo en tu celular y no incluye datos personales.\n\n'
                      'Tus datos no se venden ni se entregan a otras personas.')),
              _buildSettingTile(Icons.receipt_long_outlined, 'Registro de actividad', onTap: () =>
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RegistroScreen()))),
            ]),
            const SizedBox(height: 16),
            _buildLogoutButton(),
            const SizedBox(height: 32),
            _buildFooter(),
            const SizedBox(height: 40),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: const Color(0xFFF1F8E9),
      elevation: 0,
      automaticallyImplyLeading: false,
      title: const LogotipoPlantAI(),
      actions: [
        IconButton(
          tooltip: 'Notificaciones',
          icon: const Icon(Icons.notifications_none_rounded, color: AppColors.deepGreen),
          onPressed: () => mostrarNotificaciones(context),
        ),
      ],
    );
  }

  Widget _buildProfileHeader() {
    return Column(
      children: [
        const SizedBox(height: 20),
        GestureDetector(
          onTap: _cambiarFoto,
          child: Stack(
            alignment: Alignment.bottomRight,
            children: [
              FotoOriginal(
                child: Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFE8F5E9),
                    border: Border.all(color: Colors.white, width: 4),
                    image: _fotoPerfil != null
                        ? DecorationImage(image: NetworkImage(_fotoPerfil!), fit: BoxFit.cover)
                        : null,
                  ),
                  child: _subiendoFoto
                      ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                      : _fotoPerfil == null
                          ? const Icon(Icons.person, size: 60, color: Colors.grey)
                          : null,
                ),
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(color: Color(0xFF1E4A0A), shape: BoxShape.circle),
                child: const Icon(Icons.photo_camera_outlined, color: Colors.white, size: 16),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          _currentUser?.displayName ?? 'Usuario',
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.black),
        ),
        Text(
          _currentUser?.email ?? '',
          style: const TextStyle(fontSize: 14, color: Colors.black54),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: _editarPerfil,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: AppColors.deepGreen,
            elevation: 0,
            side: const BorderSide(color: AppColors.deepGreen),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
          ),
          child: const Text('Editar Perfil', style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }

  Widget _buildSection(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
          child: Text(
            title,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1.0),
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(children: children),
        ),
      ],
    );
  }

  Widget _buildSettingTile(IconData icon, String title, {String? value, Widget? trailing, VoidCallback? onTap}) {
    return ListTile(
      leading: Icon(icon, color: AppColors.deepGreen, size: 22),
      title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (value != null) Text(value, style: const TextStyle(color: Colors.grey, fontSize: 14)),
          ?trailing,
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right, color: Colors.grey, size: 20),
        ],
      ),
      onTap: onTap,
    );
  }

  Widget _buildSwitchTile(IconData icon, String title, bool value, Function(bool) onChanged, {String? subtitle}) {
    return ListTile(
      leading: Icon(icon, color: AppColors.deepGreen, size: 22),
      title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
      subtitle: subtitle != null ? Text(subtitle, style: const TextStyle(fontSize: 13, color: Colors.black54)) : null,
      trailing: Switch(
        value: value,
        onChanged: onChanged,
        activeThumbColor: Colors.white,
        activeTrackColor: AppColors.primary,
      ),
    );
  }

  Widget _buildLogoutButton() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: ElevatedButton.icon(
        onPressed: _signOut,
        icon: const Icon(Icons.logout_rounded, color: Color(0xFFA43010)),
        label: const Text('Cerrar Sesión', style: TextStyle(color: Color(0xFFA43010), fontWeight: FontWeight.bold)),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          padding: const EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    );
  }

  Widget _buildFooter() {
    return const Column(
      children: [
        Text(
          'PlantAI versión 1.0',
          style: TextStyle(color: Colors.grey, fontSize: 11),
        ),
        SizedBox(height: 4),
        Text(
          '© 2026 PlantAI',
          style: TextStyle(color: Colors.grey, fontSize: 11),
        ),
      ],
    );
  }

  Widget _buildBottomNav() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFEEEEEE))),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildNavItem(0, Icons.home_outlined, 'Inicio', false),
            _buildNavItem(1, Icons.history_outlined, 'Historial', false),
            _buildNavItem(2, Icons.person_rounded, 'Perfil', true),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label, bool isSelected) {
    return GestureDetector(
      onTap: () {
        if (index == 0) Navigator.of(context).popUntil((route) => route.isFirst);
        if (index == 1) Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HistoryScreen()));
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: isSelected
            ? BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(12))
            : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: isSelected ? Colors.white : Colors.grey),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: isSelected ? Colors.white : Colors.grey,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
