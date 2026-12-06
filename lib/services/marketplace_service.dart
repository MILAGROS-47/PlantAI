import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/marketplace_product.dart';

class MarketplaceService {
  static const _siteId = 'MPE';

  Future<List<MarketplaceProduct>> searchProducts(String query, {int limit = 3}) async {
    final url = Uri.parse(
      'https://api.mercadolibre.com/sites/$_siteId/search?q=${Uri.encodeComponent(query)}&limit=$limit',
    );

    final response = await http.get(url);
    if (response.statusCode != 200) {
      throw Exception('Error ${response.statusCode} al buscar productos');
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final results = json['results'] as List? ?? [];
    return results.map((r) => MarketplaceProduct.fromJson(r)).toList();
  }
}