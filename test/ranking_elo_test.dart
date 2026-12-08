import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pruebas_numeros/cliente_cuentas.dart';
import 'package:pruebas_numeros/pantalla_en_linea.dart';
import 'package:pruebas_numeros/pantalla_ranking.dart';
import 'package:pruebas_numeros/sala_en_linea.dart';
import 'package:pruebas_numeros/sesion_bloc.dart';

import 'ayudas_interfaz.dart';
import 'conexion_falsa.dart';

/// Un servidor de cuentas que solo contesta el ranking.
class RankingFalso {
  List<Map<String, Object?>> filas;
  bool caido = false;
  int pedidos = 0;

  RankingFalso([this.filas = const []]);

  ClienteCuentas cliente() => ClienteCuentas(
    base: Uri.parse('http://servidor.falso'),
    cliente: MockClient((peticion) async {
      pedidos++;
      if (caido) throw http.ClientException('sin red');
      if (peticion.url.path != '/ranking') return http.Response('{}', 404);
      return http.Response(jsonEncode({'ranking': filas}), 200);
    }),
  );
}

Map<String, Object?> fila(int puesto, String usuario, int elo, int partidas) =>
    {'puesto': puesto, 'usuario': usuario, 'elo': elo, 'partidas': partidas};

void main() {
  group('lo que manda el servidor', () {
    test('cada jugador trae su Elo y el resultado cuanto cambio', () {
      final sala = SalaEnLinea.deJson(
        estadoSala(
          fase: 'terminada',
          jugadores: [
            {...jugador('ana'), 'elo': 1216},
            {...jugador('beto'), 'elo': 1184},
          ],
          resultado: {
            'ganador': 'ana',
            'motivo': 'puntos',
            'elo': {
              'ana': {'antes': 1200, 'despues': 1216},
              'beto': {'antes': 1200, 'despues': 1184},
            },
          },
        ),
      );

      expect(sala.yo('ana')!.elo, 1216);
      expect(sala.resultado!.eloDe('ANA')!.texto, '+16');
      expect(sala.resultado!.eloDe('beto')!.texto, '−16');
    });

    test('un servidor sin ranking no trae Elo', () {
      final sala = SalaEnLinea.deJson(
        estadoSala(
          fase: 'terminada',
          resultado: {'ganador': 'ana', 'motivo': 'puntos'},
        ),
      );

      expect(sala.yo('ana')!.elo, isNull);
      expect(sala.resultado!.elo, isEmpty);
    });

    test('un empate sin cambio se escribe ±0', () {
      expect(const CambioElo(1200, 1200).texto, '±0');
    });

    test('el cliente lee el ranking', () async {
      final ranking = await RankingFalso([
        fila(1, 'beto', 1216, 3),
        fila(2, 'ana', 1184, 3),
      ]).cliente().ranking();

      expect(
        [for (final f in ranking) (f.puesto, f.usuario, f.elo)],
        [(1, 'beto', 1216), (2, 'ana', 1184)],
      );
    });
  });

  group('en la pantalla en linea', () {
    late ServidorJuegoFalso servidor;
    late RankingFalso ranking;

    setUp(() {
      servidor = ServidorJuegoFalso(saludarSolo: false);
      ranking = RankingFalso([fila(1, 'ana', 1216, 1)]);
    });

    Future<void> abrir(WidgetTester tester, {int? elo = 1200}) async {
      pantallaGrande(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider(
            create: (_) => SesionBloc(ranking.cliente()),
            child: PantallaEnLinea(
              cuenta: const Cuenta(usuario: 'ana', token: 'token-de-ana'),
              abrir: servidor.abrir,
              esperas: const [Duration(seconds: 2)],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      servidor.mandar({
        'tipo': 'bienvenida',
        'usuario': 'ana',
        'elo': ?elo,
      });
      await tester.pump();
      await tester.pump();
    }

    Future<void> llega(WidgetTester tester, Map<String, Object?> m) async {
      servidor.mandar(m);
      await tester.pump();
      await tester.pump();
    }

    Future<void> cerrar(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    }

    testWidgets('el lobby dice mi Elo', (tester) async {
      await abrir(tester);

      expect(find.text('Tu Elo: 1200'), findsOneWidget);
      expect(find.byKey(const Key('boton_ranking')), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('sin ranking en el servidor no se muestra el Elo', (
      tester,
    ) async {
      await abrir(tester, elo: null);

      expect(find.byKey(const Key('mi_elo')), findsNothing);
      expect(find.byKey(const Key('boton_ranking')), findsNothing);
      await cerrar(tester);
    });

    testWidgets('la sala de espera muestra el Elo de cada quien', (
      tester,
    ) async {
      await abrir(tester);
      await llega(
        tester,
        estadoSala(
          jugadores: [
            {...jugador('ana'), 'elo': 1200},
            {...jugador('beto'), 'elo': 1350},
          ],
        ),
      );

      expect(find.textContaining('·  1350'), findsOneWidget);
      expect(find.textContaining('·  1200'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('el resultado dice cuanto subio o bajo cada quien', (
      tester,
    ) async {
      await abrir(tester);
      await llega(
        tester,
        estadoSala(
          fase: 'terminada',
          jugadores: [
            {...jugador('ana', puntos: 30), 'elo': 1216},
            {...jugador('beto', puntos: 25), 'elo': 1184},
          ],
          resultado: {
            'ganador': 'ana',
            'motivo': 'puntos',
            'elo': {
              'ana': {'antes': 1200, 'despues': 1216},
              'beto': {'antes': 1200, 'despues': 1184},
            },
          },
        ),
      );

      expect(find.text('Tu Elo: 1200 → 1216 (+16)'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('cambio_elo_ana'))).data,
        '+16',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('cambio_elo_beto'))).data,
        '−16',
      );
      await cerrar(tester);
    });

    testWidgets('al volver al lobby ya se ve el Elo nuevo', (tester) async {
      await abrir(tester);
      await llega(
        tester,
        estadoSala(
          fase: 'terminada',
          jugadores: [
            {...jugador('ana', puntos: 30), 'elo': 1216},
            {...jugador('beto', puntos: 25), 'elo': 1184},
          ],
          resultado: {'ganador': 'ana', 'motivo': 'puntos'},
        ),
      );
      await llega(tester, {'tipo': 'sin_sala'});

      expect(find.text('Tu Elo: 1216'), findsOneWidget);
      await cerrar(tester);
    });

    testWidgets('ver ranking abre la lista', (tester) async {
      await abrir(tester);

      await tester.tap(find.byKey(const Key('boton_ranking')));
      await tester.pumpAndSettle();

      expect(find.byType(PantallaRanking), findsOneWidget);
      expect(find.byKey(const Key('fila_ranking_ana')), findsOneWidget);
      await cerrar(tester);
    });
  });

  group('pantalla de ranking', () {
    Future<void> abrir(WidgetTester tester, RankingFalso ranking) async {
      pantallaGrande(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: PantallaRanking(cliente: ranking.cliente(), usuario: 'ana'),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('ordena por Elo y marca quien soy', (tester) async {
      await abrir(
        tester,
        RankingFalso([
          fila(1, 'beto', 1250, 12),
          fila(2, 'ana', 1216, 1),
          fila(3, 'caro', 1100, 4),
        ]),
      );

      final beto = tester.getTopLeft(
        find.byKey(const Key('fila_ranking_beto')),
      );
      final ana = tester.getTopLeft(find.byKey(const Key('fila_ranking_ana')));
      expect(beto.dy, lessThan(ana.dy));
      expect(find.text('1250'), findsOneWidget);
      expect(find.text('1 partida'), findsOneWidget);
      expect(find.text('12 partidas'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('fila_ranking_ana')),
          matching: find.textContaining('(tú)', findRichText: true),
        ),
        findsOneWidget,
      );
    });

    testWidgets('sin partidas todavia invita a jugar', (tester) async {
      await abrir(tester, RankingFalso());

      expect(find.textContaining('Todavía nadie tiene Elo'), findsOneWidget);
      expect(find.text('Ir a jugar'), findsOneWidget);
    });

    testWidgets('sin conexion avisa y deja reintentar', (tester) async {
      final ranking = RankingFalso([fila(1, 'ana', 1216, 1)])..caido = true;
      await abrir(tester, ranking);

      expect(find.textContaining('No se pudo conectar'), findsOneWidget);

      ranking.caido = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('fila_ranking_ana')), findsOneWidget);
    });

    testWidgets('a 375 px cabe sin desbordarse', (tester) async {
      pantallaGrande(tester, tamano: const Size(375, 812));
      await tester.pumpWidget(
        MaterialApp(
          home: PantallaRanking(
            cliente: RankingFalso([
              fila(1, 'un_nombre_muy_largo_x', 99999, 1234),
            ]).cliente(),
            usuario: 'ana',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });
}
