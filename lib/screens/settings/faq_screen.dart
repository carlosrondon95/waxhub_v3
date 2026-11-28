import 'package:flutter/material.dart';

class _Faq {
  const _Faq(this.question, this.answer);
  final String question;
  final String answer;
}

class _Section {
  const _Section(this.title, this.items);
  final String title;
  final List<_Faq> items;
}

/// Preguntas frecuentes. Cada respuesta describe lo que la app hace de verdad:
/// si cambia una pantalla, hay que revisar su texto aquí.
class FaqScreen extends StatelessWidget {
  const FaqScreen({super.key});

  static const _sections = [
    _Section('Colección de discos', [
      _Faq(
        '¿Cómo añado un disco?',
        'Pulsa "Añadir disco" en el inicio o en tu colección. Escribe el '
            'artista, elígelo de la lista y busca el título: la ficha se '
            'rellena sola con los datos de Discogs. Si tu disco no aparece, '
            'completa los campos a mano.',
      ),
      _Faq(
        '¿Cómo edito o elimino un disco?',
        'Abre el menú ⋮ del disco, en la lista o en su ficha, y elige Editar '
            'o Eliminar. Tras eliminar tienes unos segundos para pulsar '
            '"Deshacer".',
      ),
      _Faq(
        '¿Cómo busco, filtro y ordeno?',
        'El buscador encuentra por título, artista, género, sello, año o '
            'estilo. Debajo puedes ver solo favoritos, cambiar el orden '
            '(título, artista, año o fecha en que lo añadiste) e invertirlo '
            'con la flecha.',
      ),
      _Faq(
        '¿Puedo cambiar la vista?',
        'Sí. El icono de vista alterna entre lista, cuadrícula y carrusel, y '
            'la app recuerda la que elijas.',
      ),
      _Faq(
        '¿Cómo marco un favorito?',
        'Toca el corazón junto al disco en la lista o el botón flotante de '
            'su ficha.',
      ),
      _Faq(
        '¿Qué es "Deseados"?',
        'Una lista aparte para los discos que quieres conseguir. Al '
            'guardarlos elige "Lo quiero"; cuando lo tengas, abre su menú y '
            'pulsa "Ya lo tengo".',
      ),
      _Faq(
        '¿Dónde veo el tracklist?',
        'En la ficha del disco, si viene de Discogs. En discos antiguos, '
            'entra en Editar y pulsa "Actualizar desde Discogs".',
      ),
    ]),
    _Section('Listas', [
      _Faq(
        '¿Cómo creo una lista?',
        'En Colección pulsa "Crear listas" o "Gestionar", o entra en '
            'Ajustes → Mis listas.',
      ),
      _Faq(
        '¿Cómo añado discos a una lista?',
        'Abre el menú ⋮ del disco, elige "Listas" y marca las que quieras. '
            'Un disco puede estar en varias.',
      ),
      _Faq(
        '¿Qué pasa si borro una lista?',
        'Solo desaparece la lista: los discos siguen en tu colección.',
      ),
    ]),
    _Section('Tiendas de discos', [
      _Faq(
        '¿Cómo veo tiendas cercanas?',
        'Pulsa "Tiendas cercanas" en el inicio. Verás un mapa con las '
            'tiendas de música de la zona y una lista ordenada por distancia.',
      ),
      _Faq(
        '¿Cómo busco en otra zona?',
        'Mueve el mapa y pulsa "Buscar en esta zona". El botón de mira '
            'vuelve a tu ubicación.',
      ),
      _Faq(
        '¿Cómo actualizo la lista de tiendas?',
        'Desliza la lista hacia abajo o pulsa el icono de actualizar.',
      ),
      _Faq(
        '¿Cómo veo los datos de una tienda?',
        'Toca su marcador o su nombre: verás la dirección, el horario y el '
            'contacto si están disponibles, y el botón "Cómo llegar".',
      ),
      _Faq(
        '¿Cómo cambio el radio o el estilo del mapa?',
        'En Ajustes → Ajustes de mapa elige el radio (1–50 km) y el estilo '
            'claro, oscuro o automático.',
      ),
      _Faq(
        '¿Y si deniego la ubicación?',
        'El mapa sigue funcionando: muévelo y busca en la zona que quieras. '
            'Para usar tu posición, activa el permiso en los ajustes del '
            'dispositivo.',
      ),
      _Faq(
        '¿De dónde salen las tiendas?',
        'De OpenStreetMap, un mapa colaborativo. Si falta una tienda, '
            'cualquiera puede añadirla en openstreetmap.org.',
      ),
    ]),
    _Section('Notificaciones y apariencia', [
      _Faq(
        '¿Qué notificaciones envía la app?',
        'Solo una, opcional: al abrir el mapa te avisa si hay una tienda a '
            'menos de 1 km. Actívala en Ajustes → Notificaciones. Solo en la '
            'app móvil.',
      ),
      _Faq(
        '¿Cómo cambio el tema?',
        'En Ajustes → Tema y apariencia elige Claro, Oscuro o Automático.',
      ),
    ]),
    _Section('Informe de uso', [
      _Faq(
        '¿Qué incluye el informe?',
        'El tamaño de tu colección, cuántos discos has añadido y marcado '
            'como favoritos en el periodo que elijas, y tus artistas, '
            'géneros y décadas más presentes.',
      ),
    ]),
    _Section('Sin conexión', [
      _Faq(
        '¿Qué pasa si no tengo internet?',
        'Puedes consultar tu colección y editarla: los cambios se guardan en '
            'el dispositivo y se sincronizan al reconectar. La búsqueda en '
            'Discogs, el mapa y la subida de imágenes sí necesitan conexión.',
      ),
    ]),
    _Section('Cuenta', [
      _Faq(
        '¿Cómo recupero mi contraseña?',
        'Pulsa "¿Olvidaste tu contraseña?" en la pantalla de acceso y sigue '
            'el enlace que recibirás por correo.',
      ),
      _Faq(
        '¿Cuántas veces puedo cambiar mi nombre?',
        'Dos. Cada nombre de usuario es único.',
      ),
      _Faq(
        '¿Cómo elimino mi cuenta?',
        'En Ajustes → Información de la cuenta. Se borran tu perfil, tus '
            'discos, tus listas y tus imágenes, y no se puede deshacer.',
      ),
      _Faq('¿Cómo cierro sesión?', 'En Ajustes, al final de la lista.'),
    ]),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Preguntas frecuentes')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final section in _sections) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                    child: Text(
                      section.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  for (final faq in section.items)
                    Card(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: ExpansionTile(
                        shape: const Border(),
                        title: Text(faq.question),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          16,
                          0,
                          16,
                          16,
                        ),
                        expandedAlignment: Alignment.centerLeft,
                        children: [Text(faq.answer)],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
