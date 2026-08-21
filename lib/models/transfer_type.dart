/// Tipos de transferencia disponibles en el mercado
enum TransferType {
  /// Compra directa - Pagar precio de mercado
  directPurchase,

  /// Negociación - Hacer oferta que puede ser negociada
  negotiation,

  /// Préstamo - Contratar temporalmente
  loan,

  /// Agente libre - Contratar sin coste de traspaso
  freeAgent,

  /// Cláusula de rescisión - Pagar cláusula para contratar
  releaseClause,
}

/// Extensión para obtener información de cada tipo
extension TransferTypeExtension on TransferType {
  String get name {
    switch (this) {
      case TransferType.directPurchase:
        return 'Compra directa';
      case TransferType.negotiation:
        return 'Negociación';
      case TransferType.loan:
        return 'Préstamo';
      case TransferType.freeAgent:
        return 'Agente libre';
      case TransferType.releaseClause:
        return 'Cláusula';
    }
  }

  String get description {
    switch (this) {
      case TransferType.directPurchase:
        return 'Pagar el precio de mercado y contratar al jugador inmediatamente';
      case TransferType.negotiation:
        return 'Hacer una oferta que puede ser aceptada, rechazada o contraofertada';
      case TransferType.loan:
        return 'Pedir prestado al jugador por una temporada';
      case TransferType.freeAgent:
        return 'Contratar jugador sin equipo sin pagar traspaso';
      case TransferType.releaseClause:
        return 'Pagar la cláusula de rescisión para contratación directa';
    }
  }

  String get icon {
    switch (this) {
      case TransferType.directPurchase:
        return '💰';
      case TransferType.negotiation:
        return '🤝';
      case TransferType.loan:
        return '🔄';
      case TransferType.freeAgent:
        return '🆓';
      case TransferType.releaseClause:
        return '⚡';
    }
  }

  String get dbValue {
    switch (this) {
      case TransferType.directPurchase:
        return 'Signing';
      case TransferType.negotiation:
        return 'Negotiation';
      case TransferType.loan:
        return 'Loan';
      case TransferType.freeAgent:
        return 'Free';
      case TransferType.releaseClause:
        return 'ReleaseClause';
    }
  }
}

/// Estado de una oferta de transferencia
enum OfferStatus { pending, accepted, rejected, counterOffer, expired }

extension OfferStatusExtension on OfferStatus {
  String get name {
    switch (this) {
      case OfferStatus.pending:
        return 'Pendiente';
      case OfferStatus.accepted:
        return 'Aceptada';
      case OfferStatus.rejected:
        return 'Rechazada';
      case OfferStatus.counterOffer:
        return 'Contraoferta';
      case OfferStatus.expired:
        return 'Expirada';
    }
  }

  String get dbValue {
    switch (this) {
      case OfferStatus.pending:
        return 'pending';
      case OfferStatus.accepted:
        return 'accepted';
      case OfferStatus.rejected:
        return 'rejected';
      case OfferStatus.counterOffer:
        return 'counter_offer';
      case OfferStatus.expired:
        return 'expired';
    }
  }
}
