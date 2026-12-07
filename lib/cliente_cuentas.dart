import 'dart:convert';

import 'package:http/http.dart' as http;

import 'servidor.dart';

class Cuenta {
  final String usuario;
  final String token;

  const Cuenta({required this.usuario, required this.token});
}

/// Un renglón del ranking.
class FilaRanking {
  final int puesto;
  final String usuario;
  final int elo;
  final int partidas;

  const FilaRanking({
    required this.puesto,
    required this.usuario,
    required this.elo,
    required this.partidas,
  });
}

class ErrorCuenta implements Exception {
  final String clave;
  final String mensaje;

  const ErrorCuenta(this.clave, this.mensaje);

  static const sinConexion = ErrorCuenta(
    'sin_conexion',
    'No se pudo conectar con el servidor.',
  );

  @override
  String toString() => 'ErrorCuenta($clave): $mensaje';
}

class ClienteCuentas {
  final String? _base;
  final http.Client _http;

  ClienteCuentas({Uri? base, http.Client? cliente})
    : _base = base?.toString(),
      _http = cliente ?? http.Client();

  Uri get base => Uri.parse(_base ?? servidorActual.value);

  Future<Cuenta> registrar(String usuario, String contrasena) =>
      _entrar('/registro', usuario, contrasena);

  Future<Cuenta> iniciarSesion(String usuario, String contrasena) =>
      _entrar('/sesion', usuario, contrasena);

  Future<void> cerrarSesion(String token) async {
    await _pedir('DELETE', '/sesion', token: token);
  }

  Future<List<FilaRanking>> ranking() async {
    final json = await _pedir('GET', '/ranking');
    return [
      for (final fila in (json['ranking'] as List? ?? const []))
        if (fila case {
          'puesto': final int puesto,
          'usuario': final String usuario,
          'elo': final int elo,
          'partidas': final int partidas,
        })
          FilaRanking(
            puesto: puesto,
            usuario: usuario,
            elo: elo,
            partidas: partidas,
          ),
    ];
  }

  void cerrar() => _http.close();

  Future<Cuenta> _entrar(String ruta, String usuario, String contrasena) async {
    final json = await _pedir(
      'POST',
      ruta,
      cuerpo: {'usuario': usuario, 'contrasena': contrasena},
    );
    return Cuenta(
      usuario: json['usuario'] as String,
      token: json['token'] as String,
    );
  }

  Future<Map<String, dynamic>> _pedir(
    String metodo,
    String ruta, {
    Map<String, dynamic>? cuerpo,
    String? token,
  }) async {
    final peticion = http.Request(metodo, base.resolve(ruta));
    peticion.headers['content-type'] = 'application/json';
    if (token != null) {
      peticion.headers['authorization'] = 'Bearer $token';
    }
    if (cuerpo != null) {
      peticion.body = jsonEncode(cuerpo);
    }

    final http.Response respuesta;
    try {
      respuesta = await http.Response.fromStream(await _http.send(peticion));
    } on Exception {
      throw ErrorCuenta(
        ErrorCuenta.sinConexion.clave,
        'No se pudo conectar con el servidor en ${base.authority}. Revisa '
        'que esté prendido y que estés en la misma red.',
      );
    }

    final json = _decodificar(respuesta.body);
    if (respuesta.statusCode >= 400) {
      throw ErrorCuenta(
        json['error'] as String? ?? 'desconocido',
        json['mensaje'] as String? ?? 'El servidor respondio con un error.',
      );
    }
    return json;
  }

  static Map<String, dynamic> _decodificar(String texto) {
    if (texto.isEmpty) {
      return {};
    }
    try {
      final json = jsonDecode(texto);
      return json is Map<String, dynamic> ? json : {};
    } on FormatException {
      return {};
    }
  }
}
