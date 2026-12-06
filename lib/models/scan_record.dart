import 'package:cloud_firestore/cloud_firestore.dart';

class ScanRecord {
  final String id;
  final String cropName;
  final String diagnosis;
  final bool isHealthy;
  final double confidence;
  final String? imageUrl;
  final DateTime timestamp;
  final Map<String, dynamic>? treatmentPlan;
  final List<Map<String, dynamic>>? marketplaceProducts;
  final bool aiFailed;
  final String? clase;

  ScanRecord({
    required this.id,
    required this.cropName,
    required this.diagnosis,
    required this.isHealthy,
    required this.confidence,
    this.imageUrl,
    required this.timestamp,
    this.treatmentPlan,
    this.marketplaceProducts,
    this.aiFailed = false,
    this.clase,
  });

  factory ScanRecord.fromFirestore(DocumentSnapshot doc) {
    final data = (doc.data() as Map<String, dynamic>?) ?? {};
    return ScanRecord(
      id: doc.id,
      cropName: data['cropName'] ?? '',
      diagnosis: data['diagnosis'] ?? '',
      isHealthy: data['isHealthy'] ?? false,
      confidence: (data['confidence'] as num?)?.toDouble() ?? 0.0,
      imageUrl: data['imageUrl'],
      timestamp: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.fromMillisecondsSinceEpoch(0),
      treatmentPlan: data['treatmentPlan'] != null ? Map<String, dynamic>.from(data['treatmentPlan']) : null,
      marketplaceProducts: data['marketplaceProducts'] != null
          ? List<Map<String, dynamic>>.from((data['marketplaceProducts'] as List).map((p) => Map<String, dynamic>.from(p)))
          : null,
      aiFailed: data['aiFailed'] ?? false,
      clase: data['clase'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'cropName': cropName,
      'diagnosis': diagnosis,
      'isHealthy': isHealthy,
      'confidence': confidence,
      'imageUrl': imageUrl,
      'timestamp': Timestamp.fromDate(timestamp),
      'treatmentPlan': treatmentPlan,
      'marketplaceProducts': marketplaceProducts,
      'aiFailed': aiFailed,
    };
  }
}