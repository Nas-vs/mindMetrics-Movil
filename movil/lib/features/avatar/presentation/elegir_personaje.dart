import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/personaje_avatar.dart';
import 'avatar_controlador.dart';
import 'avatar_mascota.dart';

/// Recuerda la mascota elegida en el celular (no es un dato sensible).
class PreferenciaPersonaje {
  static const _clave = 'avatar_personaje';

  static Future<PersonajeAvatar?> leer() async {
    try {
      final id = (await SharedPreferences.getInstance()).getString(_clave);
      return id == null ? null : PersonajesAvatar.porId(id);
    } catch (_) {
      return null;
    }
  }

  static Future<void> guardar(PersonajeAvatar p) async {
    try {
      await (await SharedPreferences.getInstance()).setString(_clave, p.id);
    } catch (_) {}
  }
}

/// Hoja para elegir con qué mascota conversar (Nimbus o Plip).
/// Devuelve null si el usuario la cierra.
Future<PersonajeAvatar?> elegirPersonaje(
  BuildContext context, {
  PersonajeAvatar? actual,
}) {
  return showModalBottomSheet<PersonajeAvatar>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useRootNavigator: true,
    builder: (_) => _HojaPersonaje(actual: actual ?? PersonajesAvatar.nimbus),
  );
}

class _HojaPersonaje extends StatefulWidget {
  const _HojaPersonaje({required this.actual});
  final PersonajeAvatar actual;

  @override
  State<_HojaPersonaje> createState() => _HojaPersonajeState();
}

class _HojaPersonajeState extends State<_HojaPersonaje> {
  late PersonajeAvatar _elegido = widget.actual;
  final _controladores = {
    for (final p in PersonajesAvatar.todos) p.id: AvatarControlador(),
  };

  static const _descripciones = {
    'nimbus': 'Una nube tranquila que flota y te escucha con calma.',
    'plip': 'Una gota alegre y curiosa que rebota de emoción.',
  };

  @override
  void dispose() {
    for (final c in _controladores.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Elige tu compañero',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            const Text(
              'Te acompañará en la evaluación. Puedes cambiarlo cuando quieras.',
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                for (final p in PersonajesAvatar.todos)
                  Expanded(
                    child: Semantics(
                      selected: p.id == _elegido.id,
                      button: true,
                      label: p.nombre,
                      child: GestureDetector(
                        key: ValueKey('personaje_${p.id}'),
                        onTap: () {
                          setState(() => _elegido = p);
                          _controladores[p.id]!.hablar();
                          Future.delayed(const Duration(milliseconds: 900), () {
                            if (mounted) _controladores[p.id]!.detener();
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              width: 3,
                              color: p.id == _elegido.id
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.transparent,
                            ),
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                          ),
                          child: Column(
                            children: [
                              AvatarMascota(
                                personaje: p,
                                controlador: _controladores[p.id]!,
                                tamano: 110,
                              ),
                              Text(
                                p.nombre,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _descripciones[p.id] ?? '',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('confirmar_personaje'),
              onPressed: () => Navigator.pop(context, _elegido),
              child: Text('Conversar con ${_elegido.nombre}'),
            ),
          ],
        ),
      ),
    );
  }
}
