class MarketplaceProduct {
  final String id;
  final String title;
  final double price;
  final String currency;
  final String thumbnail;
  final String permalink;

  MarketplaceProduct({
    required this.id,
    required this.title,
    required this.price,
    required this.currency,
    required this.thumbnail,
    required this.permalink,
  });

  factory MarketplaceProduct.fromJson(Map<String, dynamic> json) {
    return MarketplaceProduct(
      id: json['id'] ?? '',
      title: json['title'] ?? '',
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      currency: json['currency_id'] ?? 'PEN',
      thumbnail: (json['thumbnail'] as String? ?? '').replaceFirst('http://', 'https://'),
      permalink: json['permalink'] ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'price': price,
      'currency': currency,
      'thumbnail': thumbnail,
      'permalink': permalink,
    };
  }

  Map<String, dynamic> toStoredJson() => toMap();

  factory MarketplaceProduct.fromStoredJson(Map<String, dynamic> json) {
    return MarketplaceProduct(
      id: json['id'] ?? '',
      title: json['title'] ?? '',
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      currency: json['currency'] ?? 'PEN',
      thumbnail: json['thumbnail'] ?? '',
      permalink: json['permalink'] ?? '',
    );
  }
}
