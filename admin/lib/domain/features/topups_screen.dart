// "Yape", "Plin", or "Yape (Mercado Pago)" when paid inside the app.

String topUpMedium(Map<String, dynamic> t) => t['via'] == 'mercadopago'
    ? 'Yape (Mercado Pago)'
    : t['method'] == 'plin'
    ? 'Plin'
    : 'Yape';
