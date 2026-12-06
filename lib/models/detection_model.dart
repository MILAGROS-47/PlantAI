import 'package:cloud_firestore/cloud_firestore.dart';

class Detection {
  final String? id;
  final String disease;
  final double confidence;
  final String recommendation;
  final Timestamp timestamp;
  final String userId;

  Detection({
    this.id,
    required this.disease,
    required this.confidence,
    required this.recommendation,
    required this.timestamp,
    required this.userId,
  });

  factory Detection.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Detection.fromMap(data, id: doc.id);
  }

  factory Detection.fromMap(Map<String, dynamic> map, {String? id}) {
    return Detection(
      id: id ?? map['id'] as String?,
      disease: map['disease'] as String? ?? 'Desconocido',
      confidence: (map['confidence'] ?? 0.0).toDouble(),
      recommendation: map['recommendation'] as String? ?? '',
      timestamp: map['timestamp'] as Timestamp? ?? Timestamp.now(),
      userId: map['userId'] as String? ?? 'anonymous',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'disease': disease,
      'confidence': confidence,
      'recommendation': recommendation,
      'timestamp': timestamp,
      'userId': userId,
    };
  }

  Map<String, dynamic> toDetectionData() => {
    ...toMap(),
    if (id != null) 'id': id,
  };
}