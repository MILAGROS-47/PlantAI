import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/scan_record.dart';

class ScanService {
  final _db = FirebaseFirestore.instance;

  String get _userId {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('No hay una sesión iniciada');
    }
    return user.uid;
  }

  CollectionReference get _scansRef =>
      _db.collection('users').doc(_userId).collection('scans');

  Future<String> saveScan({
    required String cropName,
    required String diagnosis,
    required bool isHealthy,
    required double confidence,
    String? imageUrl,
    String? clase,
  }) async {
    final record = ScanRecord(
      id: '',
      cropName: cropName,
      diagnosis: diagnosis,
      isHealthy: isHealthy,
      confidence: confidence,
      imageUrl: imageUrl,
      timestamp: DateTime.now(),
    );
    final docRef = _scansRef.doc();
    docRef.set({
      ...record.toMap(),
      'clase': ?clase,
    }).catchError((e) => debugPrint('FIRESTORE: no se pudo guardar el análisis -> $e'));
    return docRef.id;
  }

  Future<void> updateScanResult(
      String scanId, {
        required Map<String, dynamic> treatmentPlan,
        required List<Map<String, dynamic>> marketplaceProducts,
        required bool aiFailed,
      }) async {
    await _scansRef.doc(scanId).update({
      'treatmentPlan': treatmentPlan,
      'marketplaceProducts': marketplaceProducts,
      'aiFailed': aiFailed,
    });
  }

  static const tiempoLimite = Duration(seconds: 15);

  Stream<List<ScanRecord>> watchAllScans() => _conLimite(
        () => _scansRef.orderBy('timestamp', descending: true).snapshots(),
        respaldo: () => _scansRef.orderBy('timestamp', descending: true)
            .get(const GetOptions(source: Source.cache)),
      );

  Stream<List<ScanRecord>> watchRecentScans({int limit = 3}) => _conLimite(
        () => _scansRef.orderBy('timestamp', descending: true).limit(limit).snapshots(),
      );

  static String explicarError(Object? e) {
    final t = e.toString();
    if (e is TimeoutException) return 'El servidor no respondió. Revisa tu internet e inténtalo otra vez.';
    if (t.contains('permission-denied')) return 'Sin permiso para leer tus análisis (reglas de Firestore). Código: permission-denied';
    if (t.contains('unavailable')) return 'Sin conexión con el servidor. Código: unavailable';
    if (t.contains('failed-precondition')) return 'Falta configurar la base de datos. Código: failed-precondition';
    if (t.contains('No hay una sesión')) return 'La sesión se cerró. Vuelve a iniciar sesión.';
    return 'Detalle: ${t.length > 120 ? t.substring(0, 120) : t}';
  }

  List<ScanRecord> _aLista(QuerySnapshot snap) {
    final lista = <ScanRecord>[];
    for (final d in snap.docs) {
      try {
        lista.add(ScanRecord.fromFirestore(d));
      } catch (e) {
        debugPrint('FIRESTORE: análisis ${d.id} con datos inválidos, se omite -> $e');
      }
    }
    return lista;
  }

  Stream<List<ScanRecord>> _conLimite(Stream<QuerySnapshot> Function() origen,
      {Future<QuerySnapshot> Function()? respaldo}) {
    return Stream<List<ScanRecord>>.multi((ctrl) {
      var primero = true;
      Timer? reloj;

      reloj = Timer(tiempoLimite, () async {
        debugPrint('FIRESTORE: sin respuesta en ${tiempoLimite.inSeconds}s '
            '(revisa internet, que exista la base de datos y las reglas)');
        if (respaldo != null) {
          try {
            final cache = await respaldo();
            if (cache.docs.isNotEmpty && primero && !ctrl.isClosed) {
              debugPrint('FIRESTORE: se muestran ${cache.docs.length} análisis guardados en el celular');
              ctrl.add(_aLista(cache));
              return;
            }
          } catch (_) {}
        }
        if (primero && !ctrl.isClosed) {
          ctrl.addError(TimeoutException('Firestore no respondió', tiempoLimite));
        }
      });

      final sub = origen().listen(
        (snap) {
          reloj?.cancel();
          if (primero) {
            primero = false;
            debugPrint('FIRESTORE: ${snap.docs.length} análisis '
                '(${snap.metadata.isFromCache ? "del celular" : "del servidor"})');
          }
          ctrl.add(_aLista(snap));
        },
        onError: (Object e, StackTrace st) {
          reloj?.cancel();
          debugPrint('FIRESTORE: error al leer análisis -> $e');
          ctrl.addError(e, st);
        },
        onDone: ctrl.close,
      );

      ctrl.onCancel = () {
        reloj?.cancel();
        return sub.cancel();
      };
    });
  }

  Future<void> updateScan(String scanId, Map<String, dynamic> data) async {
    await _scansRef.doc(scanId).update(data);
  }

  Future<void> deleteScan(String scanId) async {
    await _scansRef.doc(scanId).delete();
  }
}