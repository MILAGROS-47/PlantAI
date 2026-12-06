import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/marketplace_product.dart';

class CatalogService {
  final _client = Supabase.instance.client;

  Future<List<MarketplaceProduct>> getProducts({
    required String disease,
    required String severity,
    int limit = 10,
  }) async {
    final response = await _client
        .from('product_catalog')
        .select()
        .eq('disease', disease)
        .eq('severity', severity)
        .limit(limit);

    return (response as List).map((r) => MarketplaceProduct(
      id: r['id'].toString(),
      title: r['product_name'] ?? '',
      price: (r['price'] as num?)?.toDouble() ?? 0.0,
      currency: r['currency'] ?? 'PEN',
      thumbnail: r['image_url'] ?? '',
      permalink: r['purchase_url'] ?? '',
    )).toList();
  }
}