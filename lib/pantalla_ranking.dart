import 'package:flutter/material.dart';

import 'avatar_usuario.dart';
import 'cliente_cuentas.dart';

const Color _texto = Color(0xFF111827);
const Color _secundario = Color(0xFF6B7280);
const Color _borde = Color(0xFFE5E7EB);
const Color _dorado = Color(0xFFB45309);

const TextStyle _titulo = TextStyle(
  fontSize: 24,
  height: 1.25,
  fontWeight: FontWeight.w600,
  color: _texto,
);
const TextStyle _cuerpo = TextStyle(fontSize: 16, height: 1.5, color: _texto);
const TextStyle _apoyo = TextStyle(
  fontSize: 14,
  height: 1.5,
  color: _secundario,
);

/// La lista de jugadores ordenada por Elo, del más alto al más bajo.
class PantallaRanking extends StatefulWidget {
  final ClienteCuentas cliente;

  /// Quién mira, para resaltar su renglón.
  final String usuario;

  const PantallaRanking({
    super.key,
    required this.cliente,
    required this.usuario,
  });

  @override
  State<PantallaRanking> createState() => _PantallaRankingState();
}

class _PantallaRankingState extends State<PantallaRanking> {
  late Future<List<FilaRanking>> _filas = widget.cliente.ranking();

  void _recargar() {
    final filas = widget.cliente.ranking();
    setState(() {
      _filas = filas;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ranking'),
        actions: [
          IconButton(
            key: const Key('recargar_ranking'),
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _recargar,
          ),
        ],
      ),
      body: FutureBuilder<List<FilaRanking>>(
        future: _filas,
        builder: (context, foto) {
          if (foto.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (foto.hasError) {
            final error = foto.error;
            return _Mensaje(
              icono: Icons.cloud_off_outlined,
              texto: error is ErrorCuenta
                  ? error.mensaje
                  : 'No se pudo cargar el ranking.',
              boton: FilledButton(
                onPressed: _recargar,
                child: const Text('Reintentar'),
              ),
            );
          }
          final filas = foto.data ?? const [];
          if (filas.isEmpty) {
            return _Mensaje(
              icono: Icons.leaderboard_outlined,
              texto:
                  'Todavía nadie tiene Elo. Juega una partida en línea para '
                  'entrar al ranking.',
              boton: FilledButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Ir a jugar'),
              ),
            );
          }
          return _Lista(filas: filas, usuario: widget.usuario);
        },
      ),
    );
  }
}

class _Lista extends StatelessWidget {
  final List<FilaRanking> filas;
  final String usuario;

  const _Lista({required this.filas, required this.usuario});

  @override
  Widget build(BuildContext context) {
    final colores = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 32, 16, 48),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Ranking', style: _titulo),
              const SizedBox(height: 8),
              const Text(
                'Todos empiezan con 1200. Ganarle a alguien con más Elo da '
                'más puntos; perder contra alguien con menos quita más.',
                style: _apoyo,
              ),
              const SizedBox(height: 24),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: _borde),
                  borderRadius: BorderRadius.circular(8),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < filas.length; i++) ...[
                      if (i > 0) const Divider(height: 1, color: _borde),
                      _Fila(
                        fila: filas[i],
                        esTu:
                            filas[i].usuario.toLowerCase() ==
                            usuario.toLowerCase(),
                        resaltado: colores.primaryContainer.withValues(
                          alpha: 0.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Fila extends StatelessWidget {
  final FilaRanking fila;
  final bool esTu;
  final Color resaltado;

  const _Fila({
    required this.fila,
    required this.esTu,
    required this.resaltado,
  });

  @override
  Widget build(BuildContext context) {
    final podio = fila.puesto <= 3;
    return Container(
      key: Key('fila_ranking_${fila.usuario}'),
      color: esTu ? resaltado : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            child: Text(
              '${fila.puesto}',
              style: _cuerpo.copyWith(
                fontWeight: FontWeight.w600,
                color: podio ? _dorado : _secundario,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 8),
          const AvatarUsuario(tamano: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    text: fila.usuario,
                    children: [
                      if (esTu)
                        const TextSpan(
                          text: '  (tú)',
                          style: TextStyle(color: _secundario),
                        ),
                    ],
                  ),
                  style: _cuerpo.copyWith(fontWeight: FontWeight.w500),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  fila.partidas == 1
                      ? '1 partida'
                      : '${fila.partidas} partidas',
                  style: _apoyo,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '${fila.elo}',
            style: _cuerpo.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _Mensaje extends StatelessWidget {
  final IconData icono;
  final String texto;
  final Widget boton;

  const _Mensaje({
    required this.icono,
    required this.texto,
    required this.boton,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icono, size: 40, color: _secundario),
              const SizedBox(height: 16),
              Text(texto, textAlign: TextAlign.center, style: _cuerpo),
              const SizedBox(height: 24),
              boton,
            ],
          ),
        ),
      ),
    );
  }
}
