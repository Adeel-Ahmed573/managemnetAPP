import '../../../../core/utilities/app_date.dart';

class UcCycle {
  const UcCycle({
    required this.id,
    required this.accountId,
    required this.purchaseDate,
    required this.quantity,
    required this.giftUc,
    required this.returnUc,
    this.costTransactionId,
    this.costAmount,
    this.paymentMethod,
    required this.status,
    this.notes,
    required this.createdAt,
  });

  final int id;
  final int accountId;
  final AppDate purchaseDate;
  final int quantity;
  final int giftUc;
  final int returnUc;
  final int? costTransactionId;
  final double? costAmount;
  final String? paymentMethod;
  final String status;
  final String? notes;
  final String createdAt;

  int get totalUc => quantity + giftUc + returnUc;

  factory UcCycle.fromMap(Map<String, Object?> map) {
    return UcCycle(
      id: map['id'] as int,
      accountId: map['account_id'] as int,
      purchaseDate: AppDate.parse(map['purchase_date'] as String),
      quantity: (map['quantity'] as num).toInt(),
      giftUc: (map['gift_uc'] as num).toInt(),
      returnUc: (map['return_uc'] as num).toInt(),
      costTransactionId: map['cost_transaction_id'] as int?,
      costAmount: (map['cost_amount'] as num?)?.toDouble(),
      paymentMethod: map['payment_method'] as String?,
      status: map['status'] as String,
      notes: map['notes'] as String?,
      createdAt: map['created_at'] as String,
    );
  }
}

class UcPurchaseRequest {
  const UcPurchaseRequest({
    required this.accountId,
    required this.purchaseDate,
    required this.quantity,
    required this.giftUc,
    required this.returnUc,
    required this.cost,
    this.paymentMethod,
    this.notes,
    this.purchaseGiftEventId,
  });

  final int accountId;
  final AppDate purchaseDate;
  final int quantity;
  final int giftUc;
  final int returnUc;
  final double cost;
  final String? paymentMethod;
  final String? notes;
  final int? purchaseGiftEventId;

  int get totalUc => quantity + giftUc + returnUc;
}
