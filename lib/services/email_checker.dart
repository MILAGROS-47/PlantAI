import 'dart:convert';

import 'package:http/http.dart' as http;

class EmailChecker {
  static const Map<String, String> _typos = {
    'gmial.com': 'gmail.com',
    'gmai.com': 'gmail.com',
    'gmail.co': 'gmail.com',
    'gmail.con': 'gmail.com',
    'gmaill.com': 'gmail.com',
    'gnail.com': 'gmail.com',
    'gamil.com': 'gmail.com',
    'hotmial.com': 'hotmail.com',
    'hotmal.com': 'hotmail.com',
    'hotmail.co': 'hotmail.com',
    'hotmail.con': 'hotmail.com',
    'outlok.com': 'outlook.com',
    'outlook.con': 'outlook.com',
    'yahoo.con': 'yahoo.com',
    'yaho.com': 'yahoo.com',
    'iclod.com': 'icloud.com',
    'icloud.con': 'icloud.com',
  };

  static Future<String?> check(String rawEmail) async {
    final email = rawEmail.trim().toLowerCase();
    final parts = email.split('@');
    if (parts.length != 2 || parts[0].isEmpty || parts[1].isEmpty) {
      return 'Correo inválido';
    }

    final domain = parts[1];

    final suggestion = _typos[domain];
    if (suggestion != null) {
      return 'El correo $email no existe. ¿Quisiste decir ${parts[0]}@$suggestion?';
    }

    try {
      final hasMail = await _domainReceivesMail(domain);
      if (!hasMail) {
        return 'El correo $email no existe: el dominio "$domain" no recibe mensajes';
      }
    } catch (_) {

    }
    return null;
  }

  static Future<bool> _domainReceivesMail(String domain) async {
    final mx = await _query(domain, 'MX');
    if (mx.status == 3) return false;
    if (mx.types.contains(15)) return true;

    final a = await _query(domain, 'A');
    if (a.types.contains(1)) return true;
    final aaaa = await _query(domain, 'AAAA');
    return aaaa.types.contains(28);
  }

  static Future<_DnsResult> _query(String domain, String type) async {
    final uri = Uri.https('dns.google', '/resolve', {
      'name': domain,
      'type': type,
    });
    final res = await http.get(uri).timeout(const Duration(seconds: 6));
    if (res.statusCode != 200) throw Exception('DNS ${res.statusCode}');

    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final answers = (json['Answer'] as List?) ?? const [];
    return _DnsResult(
      (json['Status'] as num?)?.toInt() ?? 2,
      answers.map<int>((a) => (a['type'] as num).toInt()).toSet(),
    );
  }
}

class _DnsResult {
  final int status;
  final Set<int> types;
  _DnsResult(this.status, this.types);
}