import 'dados.dart';
import 'nivel.dart';
import 'tablero.dart';

enum FaseSala { espera, anclas, juego, terminada }

enum MotivoFinal { puntos, empate, rendicion, abandono, abandonoAmbos }

class JugadorEnLinea {
  final String usuario;
  final bool conectado;
  final bool listo;
  final bool preparado;
  final int puntos;
  final bool jugoRonda;
  final bool terminado;
  final bool fuera;
  final Map<int, int> zonas;
  final Map<(int, int), int> casillas;

  final int? segundosGracia;

  /// Su Elo en el ranking. Null si el servidor no lleva ranking.
  final int? elo;

  const JugadorEnLinea({
    required this.usuario,
    this.conectado = true,
    this.listo = false,
    this.preparado = false,
    this.puntos = 0,
    this.jugoRonda = false,
    this.terminado = false,
    this.fuera = false,
    this.zonas = const {},
    this.casillas = const {},
    this.segundosGracia,
    this.elo,
  });

  bool get yaJugo => jugoRonda || terminado || fuera;

  factory JugadorEnLinea.deJson(Map<String, Object?> json) => JugadorEnLinea(
    usuario: json['usuario'] as String,
    conectado: json['conectado'] as bool? ?? true,
    listo: json['listo'] as bool? ?? false,
    preparado: json['preparado'] as bool? ?? false,
    puntos: json['puntos'] as int? ?? 0,
    jugoRonda: json['jugoRonda'] as bool? ?? false,
    terminado: json['terminado'] as bool? ?? false,
    fuera: json['fuera'] as bool? ?? false,
    casillas: {
      for (final c in (json['casillas'] as List? ?? const []))
        if (c case [final int f, final int co, final int n]) (f, co): n,
    },
    zonas: {
      for (final MapEntry(:key, :value)
          in (json['zonas'] as Map? ?? const {}).entries)
        if (int.tryParse('$key') case final zona? when value is int)
          zona: value,
    },
    segundosGracia: json['segundosGracia'] as int?,
    elo: json['elo'] as int?,
  );
}

/// Cuánto cambió el Elo de alguien con la partida.
class CambioElo {
  final int antes;
  final int despues;

  const CambioElo(this.antes, this.despues);

  int get diferencia => despues - antes;

  /// "+16", "−16" o "±0".
  String get texto => switch (diferencia) {
    > 0 => '+$diferencia',
    < 0 => '−${-diferencia}',
    _ => '±0',
  };
}

class ResultadoEnLinea {
  final String? ganador;
  final MotivoFinal motivo;

  /// Usuario -> su cambio de Elo. Vacío si la partida no contó.
  final Map<String, CambioElo> elo;

  const ResultadoEnLinea({
    required this.ganador,
    required this.motivo,
    this.elo = const {},
  });

  CambioElo? eloDe(String usuario) {
    for (final MapEntry(:key, :value) in elo.entries) {
      if (key.toLowerCase() == usuario.toLowerCase()) return value;
    }
    return null;
  }
}

class SalaEnLinea {
  final String codigo;
  final int nivel;
  final String anfitrion;
  final FaseSala fase;
  final int ronda;
  final Dados? dados;
  final int? segundosRonda;
  final bool conReloj;
  final int? metaPuntos;
  final int maximoJugadores;
  final List<JugadorEnLinea> jugadores;

  final Map<(int, int), int> mias;
  final ResultadoEnLinea? resultado;

  const SalaEnLinea({
    required this.codigo,
    required this.nivel,
    required this.anfitrion,
    this.fase = FaseSala.espera,
    this.ronda = 0,
    this.dados,
    this.segundosRonda,
    this.conReloj = true,
    this.metaPuntos,
    this.maximoJugadores = 5,
    this.jugadores = const [],
    this.mias = const {},
    this.resultado,
  });

  factory SalaEnLinea.deJson(Map<String, Object?> json) {
    final dados = json['dados'] as List?;
    final resultado = json['resultado'] as Map<String, Object?>?;
    return SalaEnLinea(
      codigo: json['codigo'] as String,
      nivel: json['nivel'] as int,
      anfitrion: json['anfitrion'] as String,
      fase: FaseSala.values.byName(json['fase'] as String),
      ronda: json['ronda'] as int? ?? 0,
      dados: dados == null ? null : Dados(dados[0] as int, dados[1] as int),
      segundosRonda: json['segundosRonda'] as int?,
      conReloj: json['conReloj'] as bool? ?? true,
      metaPuntos: json['metaPuntos'] as int?,
      maximoJugadores: json['maximoJugadores'] as int? ?? 2,
      jugadores: [
        for (final j in (json['jugadores'] as List? ?? const []))
          JugadorEnLinea.deJson(j as Map<String, Object?>),
      ],
      mias: {
        for (final c in (json['mias'] as List? ?? const []))
          ((c as List)[0] as int, c[1] as int): c[2] as int,
      },
      resultado: resultado == null
          ? null
          : ResultadoEnLinea(
              ganador: resultado['ganador'] as String?,
              motivo: MotivoFinal.values.byName(resultado['motivo'] as String),
              elo: {
                for (final MapEntry(:key, :value)
                    in (resultado['elo'] as Map? ?? const {}).entries)
                  if (value case {
                    'antes': final int antes,
                    'despues': final int despues,
                  })
                    '$key': CambioElo(antes, despues),
              },
            ),
    );
  }

  Nivel get datosNivel => nivelesOficiales.firstWhere(
    (n) => n.numero == nivel,
    orElse: () => nivel1,
  );

  bool esAnfitrion(String usuario) =>
      anfitrion.toLowerCase() == usuario.toLowerCase();

  JugadorEnLinea? yo(String usuario) => _buscar(usuario, mismo: true);

  List<JugadorEnLinea> rivales(String usuario) => [
    for (final j in jugadores)
      if (!j.fuera && j.usuario.toLowerCase() != usuario.toLowerCase()) j,
  ];

  bool get todosListos => jugadores.every((j) => j.preparado);

  bool get variosRivales => jugadores.length > 2;

  JugadorEnLinea? rival(String usuario) =>
      variosRivales ? null : _buscar(usuario, mismo: false);

  int indiceDe(String usuario) => jugadores.indexWhere(
    (j) => j.usuario.toLowerCase() == usuario.toLowerCase(),
  );

  List<JugadorEnLinea> quienesCompletaron(int zona) {
    final quienes = [
      for (final j in jugadores)
        if (j.zonas.containsKey(zona)) j,
    ];
    quienes.sort((a, b) => a.zonas[zona]!.compareTo(b.zonas[zona]!));
    return quienes;
  }

  Set<int> get zonasCompletadas => {for (final j in jugadores) ...j.zonas.keys};

  int puntosDeZona(JugadorEnLinea jugador, int zona) {
    final ronda = jugador.zonas[zona];
    final tipo = datosNivel.coloresPorZona[zona];
    if (ronda == null || tipo == null) return 0;
    final valores = datosNivel.puntosDe(tipo);
    final antes = jugadores
        .where((otro) => !identical(otro, jugador))
        .where((otro) => (otro.zonas[zona] ?? ronda) < ronda)
        .length;
    return valores[antes < valores.length ? antes : valores.length - 1];
  }

  String nombreRivales(String usuario) =>
      rival(usuario)?.usuario ?? (variosRivales ? 'los demás' : 'tu rival');

  JugadorEnLinea? _buscar(String usuario, {required bool mismo}) {
    for (final j in jugadores) {
      if ((j.usuario.toLowerCase() == usuario.toLowerCase()) == mismo) {
        return j;
      }
    }
    return null;
  }
}

Tablero tableroCon(Nivel nivel, Map<(int, int), int> casillas) {
  final tablero = Tablero.deNivel(nivel);
  casillas.forEach((celda, numero) {
    final (fila, columna) = celda;
    if (fila < tablero.valores.length &&
        columna < tablero.valores[fila].length) {
      tablero.valores[fila][columna] = numero;
    }
  });
  return tablero;
}

Map<String, List<int>> tablaDePuntos(Nivel nivel) => {
  for (final zona in Tablero.deNivel(nivel).zonas()) '${zona.id}': zona.puntos,
};

List<int> zonasCompletas(Tablero tablero) => [
  for (final zona in tablero.zonasCompletas()) zona.id,
];

bool hayJugadaCon(Tablero tablero, Dados dados) =>
    tablero.celdasPosibles(dados.primero, dados.segundo).isNotEmpty ||
    tablero.celdasPosibles(dados.segundo, dados.primero).isNotEmpty;
